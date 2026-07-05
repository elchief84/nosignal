enum BackoffStrategy { fixed, linear, exponential }

class RetryPolicy {
  final int maxAttempts;
  final Duration baseDelay;
  final BackoffStrategy strategy;
  final Set<int> retryableStatusCodes;

  const RetryPolicy({
    required this.maxAttempts,
    required this.baseDelay,
    this.strategy = BackoffStrategy.exponential,
    this.retryableStatusCodes = const {
      408,
      429,
      500,
      502,
      503,
      504,
    },
  });

  static const RetryPolicy none = RetryPolicy(
    maxAttempts: 1,
    baseDelay: Duration.zero,
  );

  bool isRetryableStatusCode(int statusCode) {
    return retryableStatusCodes.contains(statusCode);
  }

  bool shouldRetry({required int attempts, required int statusCode}) {
    if (attempts >= maxAttempts) return false;
    return isRetryableStatusCode(statusCode);
  }

  Duration delayForAttempt({required int attempts}) {
    if (attempts <= 0) return Duration.zero;

    switch (strategy) {
      case BackoffStrategy.fixed:
        return baseDelay;
      case BackoffStrategy.linear:
        return baseDelay * attempts;
      case BackoffStrategy.exponential:
        return baseDelay * (1 << (attempts - 1));
    }
  }
}
