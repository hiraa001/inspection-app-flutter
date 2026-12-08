import 'dart:math';

/// Exponential back-off with an upper limit and optional jitter.
///
/// attempt 1 -> base, 2 -> 2 x base, 3 -> 4 x base, ... never more than
/// [max]. Jitter spreads retries out (+/- [jitter] of the delay) so many
/// devices coming back online at once don't all hit the server together.
class Backoff {
  const Backoff({
    this.base = const Duration(seconds: 2),
    this.max = const Duration(minutes: 1),
    this.jitter = 0.2,
  }) : assert(jitter >= 0 && jitter < 1);

  final Duration base;
  final Duration max;
  final double jitter;

  Duration delayFor(int attempt, {Random? random}) {
    if (attempt < 1) return Duration.zero;
    // Cap the exponent so the shift can never overflow.
    final factor = 1 << min(attempt - 1, 30);
    final raw = base.inMilliseconds * factor;
    final capped = min(raw, max.inMilliseconds);
    if (jitter == 0) return Duration(milliseconds: capped);
    final spread = (random ?? Random()).nextDouble() * 2 - 1; // -1 .. 1
    final withJitter = (capped * (1 + spread * jitter)).round();
    return Duration(milliseconds: min(withJitter, max.inMilliseconds));
  }
}
