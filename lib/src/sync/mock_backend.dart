import 'dart:math';

import '../data/local_store.dart';
import 'submission_api.dart';

class MockBackendConfig {
  const MockBackendConfig({
    this.latency = const Duration(milliseconds: 900),
    this.failureRate = 0.25,
    this.lostResponseRate = 0.1,
  });

  /// How long each request takes.
  final Duration latency;

  /// Chance (0..1) that a request fails before the server saves anything
  /// (like a 503 or a dropped connection).
  final double failureRate;

  /// Chance (0..1) that the server saves the record but the response never
  /// reaches the phone. This is the case idempotency keys exist for: the
  /// app must retry, and the retry must not create a duplicate.
  final double lostResponseRate;
}

/// A fake server that behaves like a real one on a bad network.
class MockBackend implements SubmissionApi {
  MockBackend({
    required JsonStore store,
    MockBackendConfig Function()? config,
    Random? random,
    Future<void> Function(Duration)? delay,
  }) : _store = store,
       _config = config ?? (() => const MockBackendConfig()),
       _random = random ?? Random(),
       _delay = delay ?? _defaultDelay;

  final JsonStore _store;
  final MockBackendConfig Function() _config;
  final Random _random;
  final Future<void> Function(Duration) _delay;

  /// Requests received since the app started.
  int requestCount = 0;

  /// Requests answered from the idempotency record instead of creating a
  /// new record (each one would have been a duplicate without the key).
  int replayCount = 0;

  /// Records actually stored on the "server".
  int get recordCount => _store.values().length;

  static Future<void> _defaultDelay(Duration d) =>
      d == Duration.zero ? Future.value() : Future.delayed(d);

  @override
  Future<SubmitResult> submit({
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  }) async {
    requestCount++;
    final config = _config();
    await _delay(config.latency);

    if (_random.nextDouble() < config.failureRate) {
      throw const SubmissionException(
        'Server unavailable (simulated 503)',
        retryable: true,
      );
    }

    if (payload['id'] is! String || payload['results'] is! Map) {
      throw const SubmissionException(
        'Rejected: payload is missing id or results (400)',
        retryable: false,
      );
    }

    // Idempotency: the same key always gets the same answer.
    final existing = _store.get(idempotencyKey);
    if (existing != null) {
      replayCount++;
      return SubmitResult(
        serverId: existing['serverId'] as String,
        replayed: true,
      );
    }

    final serverId = 'SRV-${(recordCount + 1).toString().padLeft(5, '0')}';
    await _store.put(idempotencyKey, {
      'serverId': serverId,
      'inspectionId': payload['id'],
      'receivedAt': DateTime.now().toIso8601String(),
    });

    if (_random.nextDouble() < config.lostResponseRate) {
      throw const SubmissionException(
        'No response from server (simulated timeout after save)',
        retryable: true,
      );
    }
    return SubmitResult(serverId: serverId, replayed: false);
  }
}
