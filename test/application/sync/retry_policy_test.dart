import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/sync/retry_policy.dart';

void main() {
  group('RetryPolicy', () {
    group('shouldRetry', () {
      test('should allow retry when attempts below max and status is retryable', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
        );
        expect(policy.shouldRetry(attempts: 1, statusCode: 500), true);
        expect(policy.shouldRetry(attempts: 2, statusCode: 503), true);
      });

      test('should not retry when attempts reach maxAttempts', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
        );
        expect(policy.shouldRetry(attempts: 3, statusCode: 500), false);
        expect(policy.shouldRetry(attempts: 5, statusCode: 500), false);
      });

      test('should not retry for non-retryable status code', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
        );
        expect(policy.shouldRetry(attempts: 1, statusCode: 400), false);
        expect(policy.shouldRetry(attempts: 1, statusCode: 404), false);
        expect(policy.shouldRetry(attempts: 1, statusCode: 200), false);
      });

      test('should respect custom retryable status codes', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
          retryableStatusCodes: {408, 500},
        );
        expect(policy.shouldRetry(attempts: 1, statusCode: 408), true);
        expect(policy.shouldRetry(attempts: 1, statusCode: 500), true);
        expect(policy.shouldRetry(attempts: 1, statusCode: 503), false);
      });

      test('RetryPolicy.none should not retry', () {
        const policy = RetryPolicy.none;
        expect(policy.shouldRetry(attempts: 1, statusCode: 503), false);
      });
    });

    group('delayForAttempt', () {
      test('fixed strategy should return same delay each attempt', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 2),
          strategy: BackoffStrategy.fixed,
        );
        expect(policy.delayForAttempt(attempts: 1), const Duration(seconds: 2));
        expect(policy.delayForAttempt(attempts: 3), const Duration(seconds: 2));
        expect(policy.delayForAttempt(attempts: 5), const Duration(seconds: 2));
      });

      test('linear strategy should scale linearly with attempts', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
          strategy: BackoffStrategy.linear,
        );
        expect(policy.delayForAttempt(attempts: 1), const Duration(seconds: 1));
        expect(policy.delayForAttempt(attempts: 2), const Duration(seconds: 2));
        expect(policy.delayForAttempt(attempts: 3), const Duration(seconds: 3));
      });

      test('exponential strategy should scale exponentially', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
          strategy: BackoffStrategy.exponential,
        );
        expect(policy.delayForAttempt(attempts: 1), const Duration(seconds: 1));
        expect(policy.delayForAttempt(attempts: 2), const Duration(seconds: 2));
        expect(policy.delayForAttempt(attempts: 3), const Duration(seconds: 4));
        expect(policy.delayForAttempt(attempts: 4), const Duration(seconds: 8));
      });

      test('delay for attempt 0 should return zero', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
        );
        expect(policy.delayForAttempt(attempts: 0), Duration.zero);
      });
    });

    group('isRetryableStatusCode', () {
      test('should return true for default retryable codes', () {
        const policy = RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration(seconds: 1),
        );
        expect(policy.isRetryableStatusCode(408), true);
        expect(policy.isRetryableStatusCode(429), true);
        expect(policy.isRetryableStatusCode(500), true);
        expect(policy.isRetryableStatusCode(502), true);
        expect(policy.isRetryableStatusCode(503), true);
        expect(policy.isRetryableStatusCode(504), true);
        expect(policy.isRetryableStatusCode(200), false);
        expect(policy.isRetryableStatusCode(400), false);
        expect(policy.isRetryableStatusCode(409), false);
      });
    });
  });
}
