import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:inspection_app/src/data/local_store.dart';
import 'package:inspection_app/src/sync/backoff.dart';
import 'package:inspection_app/src/sync/mock_backend.dart';
import 'package:inspection_app/src/sync/outbox_entry.dart';
import 'package:inspection_app/src/sync/submission_api.dart';
import 'package:inspection_app/src/sync/sync_service.dart';

/// A fake API that plays back a script of outcomes, one per call, and
/// records every request it receives.
class ScriptedApi implements SubmissionApi {
  ScriptedApi([List<Object> script = const []]) : _script = [...script];

  final List<Object> _script;
  final calls = <({String key, String id})>[];
  Completer<void>? gate;

  @override
  Future<SubmitResult> submit({
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    calls.add((key: idempotencyKey, id: payload['id'] as String));
    if (gate != null) await gate!.future;
    final next = _script.isEmpty ? 'ok' : _script.removeAt(0);
    if (next is Exception) throw next;
    if (next is Error) throw next;
    return SubmitResult(serverId: 'SRV-${calls.length}', replayed: false);
  }
}

/// Returns the given numbers in order (then 0.99 forever), so the mock
/// backend's "random" failures are predictable.
class SeqRandom implements Random {
  SeqRandom(this.values);
  final List<double> values;
  int _i = 0;

  @override
  double nextDouble() => _i < values.length ? values[_i++] : 0.99;
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
}

const retryable = SubmissionException('503', retryable: true);
const permanent = SubmissionException('400', retryable: false);

Map<String, dynamic> payload(String id) => {
  'id': id,
  'results': <String, dynamic>{},
};

void main() {
  late JsonStore store;
  late DateTime now;
  DateTime clock() => now;

  const noJitter = SyncConfig(
    maxAttempts: 3,
    backoff: Backoff(
      base: Duration(seconds: 2),
      max: Duration(seconds: 30),
      jitter: 0,
    ),
  );

  SyncService service(
    SubmissionApi api, {
    bool Function()? online,
    void Function(OutboxEntry)? onSynced,
  }) => SyncService(
    store: store,
    api: api,
    isOnline: online ?? () => true,
    autoSync: () => false, // tests call syncNow themselves
    config: noJitter,
    clock: clock,
    onSynced: onSynced,
    autoSchedule: false,
  );

  setUp(() {
    store = MemoryJsonStore();
    now = DateTime(2026, 1, 1, 9);
  });

  group('Backoff', () {
    test('doubles each attempt and stops at the cap', () {
      const b = Backoff(
        base: Duration(seconds: 2),
        max: Duration(seconds: 30),
        jitter: 0,
      );
      expect(
        [for (var a = 1; a <= 6; a++) b.delayFor(a).inSeconds],
        [2, 4, 8, 16, 30, 30],
      );
      expect(b.delayFor(0), Duration.zero);
      expect(
        b.delayFor(500).inSeconds,
        30,
        reason: 'no overflow on huge attempts',
      );
    });

    test('jitter stays within +/- the configured share and under the cap', () {
      const b = Backoff(
        base: Duration(seconds: 10),
        max: Duration(seconds: 60),
        jitter: 0.2,
      );
      final r = Random(1);
      for (var i = 0; i < 200; i++) {
        final ms = b.delayFor(2, random: r).inMilliseconds; // nominal 20 s
        expect(ms, inInclusiveRange(16000, 24000));
      }
      for (var i = 0; i < 200; i++) {
        expect(
          b.delayFor(10, random: r).inMilliseconds,
          lessThanOrEqualTo(60000),
        );
      }
    });
  });

  group('SyncService', () {
    test('sends a queued entry and marks it synced', () async {
      final api = ScriptedApi();
      final synced = <OutboxEntry>[];
      final s = service(api, onSynced: synced.add);

      final e = await s.enqueue(
        inspectionId: 'i1',
        label: 'A',
        payload: payload('i1'),
      );
      expect(e.status, SyncStatus.pending);
      await s.syncNow();

      final done = s.entries.single;
      expect(done.status, SyncStatus.synced);
      expect(done.serverId, 'SRV-1');
      expect(done.attempts, 1);
      expect(synced.single.inspectionId, 'i1');
      // Persisted, not just in memory.
      expect(OutboxEntry.fromJson(store.get(e.id)!).status, SyncStatus.synced);
    });

    test(
      'a retryable failure waits out the back-off before trying again',
      () async {
        final api = ScriptedApi([retryable, retryable]);
        final s = service(api);
        await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));

        await s.syncNow();
        var e = s.entries.single;
        expect(e.status, SyncStatus.pending);
        expect(e.attempts, 1);
        expect(e.lastError, '503');
        expect(e.nextAttemptAt, now.add(const Duration(seconds: 2)));

        // Too early: nothing is sent.
        now = now.add(const Duration(seconds: 1));
        await s.syncNow();
        expect(api.calls, hasLength(1));

        // Due: second attempt, which fails again and doubles the delay.
        now = now.add(const Duration(seconds: 1));
        await s.syncNow();
        e = s.entries.single;
        expect(api.calls, hasLength(2));
        expect(e.attempts, 2);
        expect(e.nextAttemptAt, now.add(const Duration(seconds: 4)));

        // Third attempt succeeds.
        now = now.add(const Duration(seconds: 4));
        await s.syncNow();
        expect(s.entries.single.status, SyncStatus.synced);
        expect(s.entries.single.attempts, 3);
      },
    );

    test('"Sync now" (force) skips the back-off wait', () async {
      final api = ScriptedApi([retryable]);
      final s = service(api);
      await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));
      await s.syncNow();
      await s.syncNow(force: true);
      expect(api.calls, hasLength(2));
      expect(s.entries.single.status, SyncStatus.synced);
    });

    test(
      'gives up after maxAttempts, and a manual retry starts again',
      () async {
        final api = ScriptedApi([retryable, retryable, retryable]);
        final s = service(api);
        await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));

        for (var i = 0; i < 3; i++) {
          await s.syncNow(force: true);
        }
        var e = s.entries.single;
        expect(e.status, SyncStatus.failed);
        expect(e.attempts, 3);
        expect(e.nextAttemptAt, isNull);

        // Failed entries are not picked up automatically.
        await s.syncNow(force: true);
        expect(api.calls, hasLength(3));

        await s.retry(e.id);
        e = s.entries.single;
        expect(e.status, SyncStatus.synced);
        expect(e.attempts, 1);
      },
    );

    test('a permanent (4xx) error fails at once without retrying', () async {
      final api = ScriptedApi([permanent]);
      final s = service(api);
      await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));
      await s.syncNow();
      final e = s.entries.single;
      expect(e.status, SyncStatus.failed);
      expect(e.attempts, 1);
      expect(e.lastError, '400');
    });

    test('unexpected errors are treated as retryable', () async {
      final api = ScriptedApi([StateError('socket closed')]);
      final s = service(api);
      await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));
      await s.syncNow();
      expect(s.entries.single.status, SyncStatus.pending);
      expect(s.entries.single.lastError, contains('socket closed'));
    });

    test('every attempt for an entry uses the same idempotency key', () async {
      final api = ScriptedApi([retryable, retryable]);
      final s = service(api);
      final e = await s.enqueue(
        inspectionId: 'i1',
        label: 'A',
        payload: payload('i1'),
      );
      for (var i = 0; i < 3; i++) {
        await s.syncNow(force: true);
      }
      expect(api.calls.map((c) => c.key).toSet(), {e.idempotencyKey});
    });

    test('entries are sent oldest first', () async {
      final api = ScriptedApi();
      final s = service(api);
      for (final id in ['first', 'second', 'third']) {
        await s.enqueue(inspectionId: id, label: id, payload: payload(id));
        now = now.add(const Duration(seconds: 1));
      }
      await s.syncNow();
      expect(api.calls.map((c) => c.id), ['first', 'second', 'third']);
    });

    test('one failing entry does not block the ones behind it', () async {
      final api = ScriptedApi([retryable, 'ok']);
      final s = service(api);
      await s.enqueue(inspectionId: 'a', label: 'a', payload: payload('a'));
      now = now.add(const Duration(seconds: 1));
      await s.enqueue(inspectionId: 'b', label: 'b', payload: payload('b'));
      await s.syncNow();
      expect(s.entries.map((e) => e.status), [
        SyncStatus.pending,
        SyncStatus.synced,
      ]);
    });

    test('does nothing while offline, then sends when back online', () async {
      var online = false;
      final api = ScriptedApi();
      final s = service(api, online: () => online);
      await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));
      await s.syncNow(force: true);
      expect(api.calls, isEmpty);
      expect(s.entries.single.status, SyncStatus.pending);

      online = true;
      await s.syncNow();
      expect(s.entries.single.status, SyncStatus.synced);
    });

    test('queueing the same inspection twice keeps one entry', () async {
      final s = service(ScriptedApi());
      final a = await s.enqueue(
        inspectionId: 'i1',
        label: 'A',
        payload: payload('i1'),
      );
      final b = await s.enqueue(
        inspectionId: 'i1',
        label: 'A',
        payload: payload('i1'),
      );
      expect(b.id, a.id);
      expect(s.entries, hasLength(1));
    });

    test('overlapping syncNow calls never send an entry twice', () async {
      final api = ScriptedApi()..gate = Completer<void>();
      final s = service(api);
      await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));

      final first = s.syncNow();
      final second = s.syncNow(force: true);
      expect(s.entries.single.status, SyncStatus.syncing);
      api.gate!.complete();
      await Future.wait([first, second]);
      expect(api.calls, hasLength(1));
      expect(s.entries.single.status, SyncStatus.synced);
    });

    test(
      'an entry left "syncing" by a closed app is sent again with the same key',
      () async {
        final api = ScriptedApi()..gate = Completer<void>();
        final before = service(api);
        final e = await before.enqueue(
          inspectionId: 'i1',
          label: 'A',
          payload: payload('i1'),
        );
        unawaited(before.syncNow());
        await Future<void>.delayed(Duration.zero);
        expect(
          OutboxEntry.fromJson(store.get(e.id)!).status,
          SyncStatus.syncing,
        );
        before.dispose(); // "the app was killed"

        final api2 = ScriptedApi();
        final after = service(api2);
        expect(after.entries.single.status, SyncStatus.pending);
        await after.syncNow();
        expect(after.entries.single.status, SyncStatus.synced);
        expect(api2.calls.single.key, e.idempotencyKey);
      },
    );

    test('a request that hangs times out and is retried', () async {
      final api = ScriptedApi()..gate = Completer<void>(); // never answers
      final s = SyncService(
        store: store,
        api: api,
        isOnline: () => true,
        autoSync: () => false,
        config: const SyncConfig(requestTimeout: Duration(milliseconds: 50)),
        clock: clock,
        autoSchedule: false,
      );
      await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));
      await s.syncNow();
      final e = s.entries.single;
      expect(e.status, SyncStatus.pending);
      expect(e.attempts, 1);
      expect(e.lastError, startsWith('Timed out'));
    });
  });

  group('MockBackend + SyncService: idempotency end to end', () {
    test(
      'a lost response is retried without creating a duplicate record',
      () async {
        // 1st request: no random failure (0.99), saved, then response lost (0.0).
        // 2nd request: no random failure (0.99), key already known -> replay.
        final backend = MockBackend(
          store: MemoryJsonStore(),
          config: () => const MockBackendConfig(
            latency: Duration.zero,
            failureRate: 0.5,
            lostResponseRate: 0.5,
          ),
          random: SeqRandom([0.99, 0.0, 0.99]),
        );
        final s = service(backend);
        await s.enqueue(inspectionId: 'i1', label: 'A', payload: payload('i1'));

        await s.syncNow();
        expect(
          s.entries.single.status,
          SyncStatus.pending,
          reason: 'the app never saw the reply',
        );
        expect(backend.recordCount, 1, reason: 'but the server did save it');

        await s.syncNow(force: true);
        final e = s.entries.single;
        expect(e.status, SyncStatus.synced);
        expect(e.serverId, 'SRV-00001');
        expect(backend.recordCount, 1);
        expect(backend.replayCount, 1);
        expect(backend.requestCount, 2);
      },
    );

    test('different submissions get different records', () async {
      final backend = MockBackend(
        store: MemoryJsonStore(),
        config: () => const MockBackendConfig(
          latency: Duration.zero,
          failureRate: 0,
          lostResponseRate: 0,
        ),
      );
      final s = service(backend);
      await s.enqueue(inspectionId: 'a', label: 'a', payload: payload('a'));
      await s.enqueue(inspectionId: 'b', label: 'b', payload: payload('b'));
      await s.syncNow();
      expect(backend.recordCount, 2);
      expect(s.entries.map((e) => e.serverId).toSet(), hasLength(2));
    });

    test('the backend rejects a malformed payload as non-retryable', () async {
      final backend = MockBackend(
        store: MemoryJsonStore(),
        config: () => const MockBackendConfig(
          latency: Duration.zero,
          failureRate: 0,
          lostResponseRate: 0,
        ),
      );
      await expectLater(
        backend.submit(idempotencyKey: 'k', payload: {'nope': 1}),
        throwsA(
          isA<SubmissionException>().having(
            (e) => e.retryable,
            'retryable',
            isFalse,
          ),
        ),
      );
    });
  });
}
