import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/use_cases/clear_scope.dart';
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
import 'package:nosignal/src/domain/events/operation_event.dart';
import 'package:nosignal/src/application/sync/sync_engine.dart';

Operation _createOperation({
  required String id,
  String scope = 'user-1',
  int sequence = 1,
}) {
  return Operation(
    id: OperationId(id),
    scope: UserScope(scope),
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
  void addEvent(OperationEvent event) {}

  @override
  Stream<OperationEvent> get events => const Stream.empty();
}

void main() {
  group('ClearScope', () {
    late OperationRepository repo;
    late ClearScope useCase;

    setUp(() {
      repo = _InMemoryOperationRepository();
      useCase = ClearScopeImpl(repo, _FakeSyncEngine());
    });

    test('should delete all operations for given scope', () async {
      await repo.save(_createOperation(id: 'op-1', scope: 'user-1'));
      await repo.save(_createOperation(id: 'op-2', scope: 'user-1'));
      await repo.save(_createOperation(id: 'op-3', scope: 'user-2'));

      await useCase(const UserScope('user-1'));

      expect(await repo.findById(const OperationId('op-1')), isNull);
      expect(await repo.findById(const OperationId('op-2')), isNull);
      expect(await repo.findById(const OperationId('op-3')), isNotNull);
    });

    test('should not affect operations of other scopes', () async {
      await repo.save(_createOperation(id: 'op-1', scope: 'user-1'));
      await repo.save(_createOperation(id: 'op-2', scope: 'user-2'));

      await useCase(const UserScope('user-1'));

      expect(await repo.findById(const OperationId('op-1')), isNull);
      expect(await repo.findById(const OperationId('op-2')), isNotNull);
    });

    test('should handle empty scope gracefully', () async {
      await useCase(const UserScope('no-ops'));
      // should not throw
    });
  });
}
