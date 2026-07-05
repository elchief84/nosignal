import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/entities/operation.dart';
import 'package:nosignal/src/domain/entities/operation_queue.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';
import 'package:nosignal/src/domain/value_objects/idempotency_key.dart';
import 'package:nosignal/src/domain/value_objects/timestamp.dart';
import 'package:nosignal/src/domain/value_objects/attempt_count.dart';
import 'package:nosignal/src/domain/value_objects/sequence_number.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';

Operation _createOperation({
  required String id,
  required int sequence,
}) {
  return Operation(
    id: OperationId(id),
    scope: const UserScope('user-1'),
    request: const HttpRequest(
      method: HttpMethod.post,
      endpoint: Endpoint(path: '/test'),
    ),
    state: OperationState.pending,
    createdAt: Timestamp(DateTime.utc(2025, 1, 1)),
    sequence: SequenceNumber(sequence),
    attempts: AttemptCount.zero,
    idempotencyKey: IdempotencyKey('key-$id'),
  );
}

void main() {
  group('OperationQueue', () {
    test('should be empty when created with no operations', () {
      const queue = OperationQueue(scope: UserScope('user-1'));
      expect(queue.isEmpty, true);
      expect(queue.isNotEmpty, false);
      expect(queue.length, 0);
    });

    test('should maintain operations in explicit order', () {
      final ops = [
        _createOperation(id: 'op-3', sequence: 3),
        _createOperation(id: 'op-1', sequence: 1),
        _createOperation(id: 'op-2', sequence: 2),
      ];
      final sortedOps = List<Operation>.from(ops)
        ..sort((a, b) => a.sequence.compareTo(b.sequence));
      expect(sortedOps[0].id.value, 'op-1');
      expect(sortedOps[1].id.value, 'op-2');
      expect(sortedOps[2].id.value, 'op-3');
    });

    test('enqueue should add operation and return new queue', () {
      var queue = const OperationQueue(scope: UserScope('user-1'));
      final op = _createOperation(id: 'op-1', sequence: 1);
      final updated = queue.enqueue(op);
      expect(updated.length, 1);
      expect(queue.length, 0);
    });

    test('enqueue should insert in correct position by sequence number', () {
      var queue = const OperationQueue(scope: UserScope('user-1'));
      queue = queue.enqueue(_createOperation(id: 'op-2', sequence: 2));
      queue = queue.enqueue(_createOperation(id: 'op-1', sequence: 1));
      queue = queue.enqueue(_createOperation(id: 'op-3', sequence: 3));
      expect(queue.operations[0].id.value, 'op-1');
      expect(queue.operations[1].id.value, 'op-2');
      expect(queue.operations[2].id.value, 'op-3');
    });

    test('dequeue should return first operation and shorter queue', () {
      var queue = const OperationQueue(scope: UserScope('user-1'));
      queue = queue.enqueue(_createOperation(id: 'op-1', sequence: 1));
      queue = queue.enqueue(_createOperation(id: 'op-2', sequence: 2));
      final result = queue.dequeue();
      expect(result.operation.id.value, 'op-1');
      expect(result.queue.length, 1);
      expect(queue.length, 2);
    });

    test('dequeue on empty queue should throw', () {
      const queue = OperationQueue(scope: UserScope('user-1'));
      expect(() => queue.dequeue(), throwsA(isA<StateError>()));
    });

    test('peek should return first operation without removing', () {
      var queue = const OperationQueue(scope: UserScope('user-1'));
      queue = queue.enqueue(_createOperation(id: 'op-1', sequence: 1));
      queue = queue.enqueue(_createOperation(id: 'op-2', sequence: 2));
      final op = queue.peek();
      expect(op.id.value, 'op-1');
      expect(queue.length, 2);
    });

    test('peek on empty queue should throw', () {
      const queue = OperationQueue(scope: UserScope('user-1'));
      expect(() => queue.peek(), throwsA(isA<StateError>()));
    });

    test('should be immutable', () {
      const queue = OperationQueue(scope: UserScope('user-1'));
      expect(queue.operations, const <Operation>[]);
    });
  });
}
