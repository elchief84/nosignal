import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/data/storage/operation_store.dart';
import 'package:nosignal/src/data/storage/in_memory_store.dart';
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
import 'package:nosignal/src/domain/state/operation_state.dart';

Operation _createOperation({
  required String id,
  String scope = 'user-1',
  OperationState state = OperationState.pending,
  int sequence = 1,
}) {
  return Operation(
    id: OperationId(id),
    scope: UserScope(scope),
    request: const HttpRequest(
      method: HttpMethod.post,
      endpoint: Endpoint(path: '/test'),
    ),
    state: state,
    createdAt: Timestamp(DateTime.utc(2025, 1, 1)),
    sequence: SequenceNumber(sequence),
    attempts: AttemptCount.zero,
    idempotencyKey: IdempotencyKey('key-$id'),
  );
}

void main() {
  group('InMemoryOperationStore', () {
    late OperationStore store;

    setUp(() {
      store = InMemoryOperationStore();
    });

    test('persist and findById should store and retrieve operation', () async {
      final op = _createOperation(id: 'op-1');
      await store.persist(op);
      final found = await store.findById(const OperationId('op-1'));
      expect(found, isNotNull);
      expect(found!.id.value, 'op-1');
    });

    test('findById should return null for unknown id', () async {
      final found = await store.findById(const OperationId('unknown'));
      expect(found, isNull);
    });

    test('persist duplicate should throw', () async {
      final op = _createOperation(id: 'op-1');
      await store.persist(op);
      expect(
        () => store.persist(op),
        throwsA(isA<DuplicateOperationException>()),
      );
    });

    test('pending should return only pending ops for scope', () async {
      await store.persist(_createOperation(id: 'op-1', scope: 'user-1', state: OperationState.pending, sequence: 1));
      await store.persist(_createOperation(id: 'op-2', scope: 'user-1', state: OperationState.confirmed, sequence: 2));
      await store.persist(_createOperation(id: 'op-3', scope: 'user-2', state: OperationState.pending, sequence: 3));
      await store.persist(_createOperation(id: 'op-4', scope: 'user-1', state: OperationState.pending, sequence: 4));

      final pending = await store.pending(const UserScope('user-1'));
      expect(pending.length, 2);
      expect(pending[0].id.value, 'op-1');
      expect(pending[1].id.value, 'op-4');
    });

    test('pending should return operations ordered by sequence', () async {
      await store.persist(_createOperation(id: 'op-2', scope: 'user-1', sequence: 2));
      await store.persist(_createOperation(id: 'op-1', scope: 'user-1', sequence: 1));
      await store.persist(_createOperation(id: 'op-3', scope: 'user-1', sequence: 3));

      final pending = await store.pending(const UserScope('user-1'));
      expect(pending[0].id.value, 'op-1');
      expect(pending[1].id.value, 'op-2');
      expect(pending[2].id.value, 'op-3');
    });

    test('updateState should change operation state', () async {
      final op = _createOperation(id: 'op-1', state: OperationState.pending);
      await store.persist(op);
      await store.updateState(const OperationId('op-1'), OperationState.syncing);

      final updated = await store.findById(const OperationId('op-1'));
      expect(updated!.state, OperationState.syncing);
    });

    test('updateState on unknown id should throw', () async {
      expect(
        () => store.updateState(const OperationId('unknown'), OperationState.syncing),
        throwsA(isA<OperationNotFoundException>()),
      );
    });

    test('updateState with invalid transition should throw', () async {
      final op = _createOperation(id: 'op-1', state: OperationState.pending);
      await store.persist(op);

      expect(
        () => store.updateState(const OperationId('op-1'), OperationState.confirmed),
        throwsA(isA<InvalidOperationStateTransition>()),
      );
    });

    test('delete should remove operation', () async {
      await store.persist(_createOperation(id: 'op-1'));
      await store.delete(const OperationId('op-1'));
      final found = await store.findById(const OperationId('op-1'));
      expect(found, isNull);
    });

    test('deleteByScope should remove all operations for scope', () async {
      await store.persist(_createOperation(id: 'op-1', scope: 'user-1'));
      await store.persist(_createOperation(id: 'op-2', scope: 'user-1'));
      await store.persist(_createOperation(id: 'op-3', scope: 'user-2'));

      await store.deleteByScope(const UserScope('user-1'));

      expect(await store.findById(const OperationId('op-1')), isNull);
      expect(await store.findById(const OperationId('op-2')), isNull);
      expect(await store.findById(const OperationId('op-3')), isNotNull);
    });
  });
}
