import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/local_store.dart';
import 'backoff.dart';
import 'outbox_entry.dart';
import 'submission_api.dart';

class SyncConfig {
  const SyncConfig({
    this.maxAttempts = 5,
    this.backoff = const Backoff(),
    this.requestTimeout = const Duration(seconds: 15),
  });

  /// After this many failed attempts in a row the entry is marked failed
  /// and waits for the user to press Retry.
  final int maxAttempts;
  final Backoff backoff;
  final Duration requestTimeout;
}

/// The outbox: a durable queue of finished inspections waiting to reach
/// the server.
///
/// * Entries are written to local storage *before* any network call, so
///   nothing is lost if the app is closed or the phone is offline.
/// * Entries are sent oldest first.
/// * A retryable failure schedules the next try with exponential back-off.
/// * Every attempt for an entry carries the same idempotency key, so a
///   retry after a lost response can never create a duplicate.
class SyncService extends ChangeNotifier {
  SyncService({
    required JsonStore store,
    required SubmissionApi api,
    required bool Function() isOnline,
    bool Function()? autoSync,
    this.config = const SyncConfig(),
    DateTime Function()? clock,
    Random? random,
    this.onSynced,
    this.autoSchedule = true,
  }) : _store = store,
       _api = api,
       _isOnline = isOnline,
       _autoSync = autoSync ?? (() => true),
       _clock = clock ?? DateTime.now,
       _random = random ?? Random() {
    _load();
  }

  final JsonStore _store;
  final SubmissionApi _api;
  final bool Function() _isOnline;
  final bool Function() _autoSync;
  final DateTime Function() _clock;
  final Random _random;
  final SyncConfig config;

  /// Called once per entry when the server accepts it.
  final void Function(OutboxEntry entry)? onSynced;

  /// When true, a timer wakes the queue up when the next back-off ends.
  /// Tests switch it off and drive time with a fake clock instead.
  final bool autoSchedule;

  final Map<String, OutboxEntry> _entries = {};
  Timer? _timer;
  Future<void>? _running;
  bool _runAgain = false;
  bool _disposed = false;

  /// All entries, oldest first.
  List<OutboxEntry> get entries {
    final list = _entries.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return List.unmodifiable(list);
  }

  int get activeCount => _entries.values.where((e) => e.isActive).length;

  bool get isSyncing => _running != null;

  OutboxEntry? entryForInspection(String inspectionId) {
    final matches = entries
        .where((e) => e.inspectionId == inspectionId)
        .toList();
    return matches.isEmpty ? null : matches.last;
  }

  void _load() {
    for (final json in _store.values()) {
      var e = OutboxEntry.fromJson(json);
      // The app was closed mid-request. We don't know if the server got it,
      // so send it again: the idempotency key makes that safe.
      if (e.status == SyncStatus.syncing) {
        e = e.copyWith(status: SyncStatus.pending, clearNextAttempt: true);
        _store.put(e.id, e.toJson());
      }
      _entries[e.id] = e;
    }
  }

  Future<void> _save(OutboxEntry e) async {
    if (_disposed) return;
    _entries[e.id] = e;
    await _store.put(e.id, e.toJson());
    if (!_disposed) notifyListeners();
  }

  /// Adds a submission to the outbox. If this inspection already has an
  /// unsent entry, that entry is returned instead of queueing it twice.
  Future<OutboxEntry> enqueue({
    required String inspectionId,
    required String label,
    required Map<String, dynamic> payload,
  }) async {
    final existing = entryForInspection(inspectionId);
    if (existing != null && existing.isActive) return existing;

    final entry = OutboxEntry(
      id: const Uuid().v4(),
      inspectionId: inspectionId,
      idempotencyKey: const Uuid().v4(),
      label: label,
      payload: payload,
      createdAt: _clock(),
    );
    await _save(entry);
    if (_autoSync()) unawaited(syncNow());
    return entry;
  }

  /// Sends every entry that is due. With [force] it also sends entries
  /// still waiting out a back-off delay (the user pressed "Sync now").
  ///
  /// Only one run happens at a time; a call during a run makes the run go
  /// round once more instead of starting a second, parallel one.
  Future<void> syncNow({bool force = false}) {
    if (_disposed) return Future.value();
    if (_running != null) {
      _runAgain = true;
      return _running!;
    }
    final run = _run(force).whenComplete(() {
      _running = null;
      _scheduleNext();
      if (!_disposed) notifyListeners();
    });
    _running = run;
    return run;
  }

  Future<void> _run(bool force) async {
    var forceThisPass = force;
    do {
      _runAgain = false;
      if (!_isOnline()) return;
      final now = _clock();
      final due = entries
          .where(
            (e) =>
                e.status == SyncStatus.pending &&
                (forceThisPass ||
                    e.nextAttemptAt == null ||
                    !e.nextAttemptAt!.isAfter(now)),
          )
          .toList();
      forceThisPass = false;
      for (final e in due) {
        if (_disposed || !_isOnline()) return;
        await _send(e);
      }
    } while (_runAgain && !_disposed);
  }

  Future<void> _send(OutboxEntry entry) async {
    await _save(entry.copyWith(status: SyncStatus.syncing));
    final attempts = entry.attempts + 1;
    try {
      final result = await _api
          .submit(idempotencyKey: entry.idempotencyKey, payload: entry.payload)
          .timeout(config.requestTimeout);
      final done = entry.copyWith(
        status: SyncStatus.synced,
        attempts: attempts,
        serverId: result.serverId,
        syncedAt: _clock(),
        clearNextAttempt: true,
        clearError: true,
      );
      await _save(done);
      onSynced?.call(done);
    } catch (error) {
      final retryable = error is SubmissionException ? error.retryable : true;
      final message = error is TimeoutException
          ? 'Timed out after ${config.requestTimeout.inSeconds}s'
          : error.toString();
      if (!retryable || attempts >= config.maxAttempts) {
        await _save(
          entry.copyWith(
            status: SyncStatus.failed,
            attempts: attempts,
            lastError: message,
            clearNextAttempt: true,
          ),
        );
      } else {
        final delay = config.backoff.delayFor(attempts, random: _random);
        await _save(
          entry.copyWith(
            status: SyncStatus.pending,
            attempts: attempts,
            lastError: message,
            nextAttemptAt: _clock().add(delay),
          ),
        );
      }
    }
  }

  /// Puts a failed entry back in the queue with a fresh set of attempts.
  /// The idempotency key stays the same.
  Future<void> retry(String entryId) async {
    final e = _entries[entryId];
    if (e == null || e.status != SyncStatus.failed) return;
    await _save(
      e.copyWith(
        status: SyncStatus.pending,
        attempts: 0,
        clearNextAttempt: true,
      ),
    );
    await syncNow();
  }

  void _scheduleNext() {
    _timer?.cancel();
    _timer = null;
    if (!autoSchedule || _disposed || !_autoSync() || !_isOnline()) return;
    final waits = _entries.values
        .where((e) => e.status == SyncStatus.pending)
        .map((e) => e.nextAttemptAt ?? _clock())
        .toList();
    if (waits.isEmpty) return;
    waits.sort();
    var delay = waits.first.difference(_clock());
    if (delay.isNegative) delay = Duration.zero;
    _timer = Timer(delay, syncNow);
  }

  /// Call when connectivity or the auto-sync setting changes.
  void onConditionsChanged() {
    if (_isOnline() && _autoSync()) {
      unawaited(syncNow());
    } else {
      _scheduleNext();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
