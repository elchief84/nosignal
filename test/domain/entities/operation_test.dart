import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/entities/operation.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';
import 'package:nosignal/src/domain/value_objects/idempotency_key.dart';
import 'package:nosignal/src/domain/value_objects/timestamp.dart';
import 'package:nosignal/src/domain/value_objects/attempt_count.dart';
import 'package:nosignal/src/domain/value_objects/sequence_number.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';

Operation _createOperation({
  OperationState state = OperationState.pending,
}) {
  return Operation(
    id: const OperationId('op-1'),
    scope: const UserScope('user-1'),
    request: const HttpRequest(
      method: HttpMethod.post,
      endpoint: Endpoint(path: '/users'),
    ),
    state: state,
    createdAt: Timestamp(DateTime.utc(2025, 1, 1)),
    sequence: const SequenceNumber(1),
    attempts: AttemptCount.zero,
    idempotencyKey: const IdempotencyKey('key-1'),
  );
}

void main() {
  group('Operation', () {
    test('should create with all required fields', () {
      final op = _createOperation();
      expect(op.id.value, 'op-1');
      expect(op.scope.value, 'user-1');
      expect(op.request.method, HttpMethod.post);
      expect(op.state, OperationState.pending);
      expect(op.sequence.value, 1);
      expect(op.attempts.value, 0);
      expect(op.idempotencyKey.value, 'key-1');
    });

    test('copyWith should create new instance with changed field', () {
      final op = _createOperation();
      final updated = op.copyWith(state: OperationState.syncing);
      expect(updated.state, OperationState.syncing);
      expect(op.state, OperationState.pending);
    });

    test('copyWith should preserve unchanged fields', () {
      final op = _createOperation();
      final updated = op.copyWith(attempts: const AttemptCount(3));
      expect(updated.attempts.value, 3);
      expect(updated.id.value, op.id.value);
      expect(updated.scope.value, op.scope.value);
      expect(updated.state, op.state);
    });

    group('transitionTo', () {
      test('should transition from pending to syncing', () {
        final op = _createOperation(state: OperationState.pending);
        final result = op.transitionTo(OperationState.syncing);
        expect(result.state, OperationState.syncing);
      });

      test('should transition from syncing to confirmed', () {
        final op = _createOperation(state: OperationState.syncing);
        final result = op.transitionTo(OperationState.confirmed);
        expect(result.state, OperationState.confirmed);
      });

      test('should transition from syncing to pending (retry)', () {
        final op = _createOperation(state: OperationState.syncing);
        final result = op.transitionTo(OperationState.pending);
        expect(result.state, OperationState.pending);
      });

      test('should transition from syncing to failed', () {
        final op = _createOperation(state: OperationState.syncing);
        final result = op.transitionTo(OperationState.failed);
        expect(result.state, OperationState.failed);
      });

      test('should transition from syncing to conflict', () {
        final op = _createOperation(state: OperationState.syncing);
        final result = op.transitionTo(OperationState.conflict);
        expect(result.state, OperationState.conflict);
      });

      test('should transition from conflict to pending (resolved)', () {
        final op = _createOperation(state: OperationState.conflict);
        final result = op.transitionTo(OperationState.pending);
        expect(result.state, OperationState.pending);
      });

      test('should transition from conflict to failed (discard)', () {
        final op = _createOperation(state: OperationState.conflict);
        final result = op.transitionTo(OperationState.failed);
        expect(result.state, OperationState.failed);
      });

      test('should transition from pending to cancelled', () {
        final op = _createOperation(state: OperationState.pending);
        final result = op.transitionTo(OperationState.cancelled);
        expect(result.state, OperationState.cancelled);
      });

      test('should throw on invalid transition', () {
        final op = _createOperation(state: OperationState.pending);
        expect(
          () => op.transitionTo(OperationState.confirmed),
          throwsA(isA<InvalidOperationStateTransition>()),
        );
      });

      test('should throw when terminal state tries to transition', () {
        final confirmed = _createOperation(state: OperationState.confirmed);
        expect(
          () => confirmed.transitionTo(OperationState.pending),
          throwsA(isA<InvalidOperationStateTransition>()),
        );

        final failed = _createOperation(state: OperationState.failed);
        expect(
          () => failed.transitionTo(OperationState.pending),
          throwsA(isA<InvalidOperationStateTransition>()),
        );

        final cancelled = _createOperation(state: OperationState.cancelled);
        expect(
          () => cancelled.transitionTo(OperationState.pending),
          throwsA(isA<InvalidOperationStateTransition>()),
        );
      });

      test('should increment attempts when transitioning to syncing', () {
        final op = _createOperation(state: OperationState.pending);
        final result = op.transitionTo(OperationState.syncing);
        expect(result.attempts.value, 1);
      });

      test('should not increment attempts when transitioning from conflict to pending', () {
        final op = _createOperation(
          state: OperationState.conflict,
        ).copyWith(attempts: const AttemptCount(2));
        final result = op.transitionTo(OperationState.pending);
        expect(result.attempts.value, 2);
      });

      test('should set lastAttemptAt when transitioning to syncing', () {
        final op = _createOperation(state: OperationState.pending);
        final result = op.transitionTo(OperationState.syncing);
        expect(result.lastAttemptAt, isNotNull);
      });

      test('should not modify original operation', () {
        final op = _createOperation(state: OperationState.pending);
        op.transitionTo(OperationState.syncing);
        expect(op.state, OperationState.pending);
        expect(op.attempts.value, 0);
      });
    });
  });
}
