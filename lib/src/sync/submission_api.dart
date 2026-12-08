/// The contract between the outbox and "the server". The app only ever
/// talks to this interface; [MockBackend] implements it for the demo, and
/// a real HTTP client would implement it in production.
abstract class SubmissionApi {
  Future<SubmitResult> submit({
    required String idempotencyKey,
    required Map<String, dynamic> payload,
  });
}

class SubmitResult {
  const SubmitResult({required this.serverId, required this.replayed});

  final String serverId;

  /// True when the server had already processed this idempotency key and
  /// returned the original result instead of creating a new record.
  final bool replayed;
}

class SubmissionException implements Exception {
  const SubmissionException(this.message, {required this.retryable});

  final String message;

  /// Network errors, timeouts and 5xx are worth retrying. A 4xx validation
  /// error will fail the same way every time, so it is not.
  final bool retryable;

  @override
  String toString() => message;
}
