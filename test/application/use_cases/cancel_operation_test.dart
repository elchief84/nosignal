import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/use_cases/cancel_operation.dart';
import 'package:nosignal/src/domain/repositories/operation_repository.dart';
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
import 'package:nosignal/src/domain/failures/failure.dart';
import 'package:nosignal/src/domain/events/operation_event.dart';
import 'package:nosignal/src/application/sync/sync_engine.dart';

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

class _InMemoryOperationRepository implements OperationRepository {
  final Map<String, Operation> _ops = {};

  @override
  Future<void> save(Operation operation) async {
    _ops[operation.id.value] = operation;
  }

  @override
  Future<Operation?> findById(OperationId id) async {
    return _ops[id.value];
  }

  @override
  Future<List<Operation>> pending(UserScope scope) async {
    final ops = _ops.values
        .where((o) => o.scope == scope && o.state == OperationState.pending)
        .toList();
    ops.sort((a, b) => a.sequence.compareTo(b.sequence));
    return ops;
  }

  @override
  Future<void> update(Operation operation) async {
    _ops[operation.id.value] = operation;
  }

  @override
  Future<void> deleteByScope(UserScope scope) async {
    _ops.removeWhere((_, op) => op.scope == scope);
  }
}

class _FakeSyncEngine implements SyncEngine {
  final List<OperationEvent> emittedEvents = [];

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> notifyNewOperation(OperationId id) async {}

  @override
  Future<void> syncScope(UserScope scope) async {}

  @override
  Future<void> clearScope(UserScope scope) async {}

  @override
  void addEvent(OperationEvent event) {
    emittedEvents.add(event);
  }

  @override
  Stream<OperationEvent> get events => const Stream.empty();
}

void main() {
  group('CancelOperation', () {
    late OperationRepository repo;
    late _FakeSyncEngine syncEngine;
    late CancelOperation useCase;

    setUp(() {
      repo = _InMemoryOperationRepository();
      syncEngine = _FakeSyncEngine();
      useCase = CancelOperationImpl(repo, syncEngine);
    });

    test('should cancel a pending operation', () async {
      await repo.save(_createOperation(id: 'op-1', state: OperationState.pending));

      await useCase(const OperationId('op-1'));

      final op = await repo.findById(const OperationId('op-1'));
      expect(op!.state, OperationState.cancelled);

      final stateChange = syncEngine.emittedEvents
          .whereType<OperationStateChanged>()
          .first;
      expect(stateChange.newState, OperationState.cancelled);
    });

    test('should throw when operation not found', () async {
      expect(
        () => useCase(const OperationId('unknown')),
        throwsA(isA<OperationNotFound>()),
      );
    });

    test('should throw when operation is already terminal', () async {
      await repo.save(_createOperation(id: 'op-1', state: OperationState.confirmed));

      expect(
        () => useCase(const OperationId('op-1')),
        throwsA(isA<InvalidOperationStateTransition>()),
      );
    });

    test('should throw when operation is syncing', () async {
      await repo.save(_createOperation(id: 'op-1', state: OperationState.syncing));

      expect(
        () => useCase(const OperationId('op-1')),
        throwsA(isA<InvalidOperationStateTransition>()),
      );
    });
  });
}
