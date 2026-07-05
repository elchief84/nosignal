import 'operation_store.dart';
import '../../domain/entities/operation.dart';
import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';
import '../../domain/state/operation_state.dart';

class DuplicateOperationException implements Exception {
  final OperationId operationId;

  const DuplicateOperationException(this.operationId);

  @override
  String toString() => 'DuplicateOperationException(operationId: $operationId)';
}

class OperationNotFoundException implements Exception {
  final OperationId operationId;

  const OperationNotFoundException(this.operationId);

  @override
  String toString() => 'OperationNotFoundException(operationId: $operationId)';
}

class InMemoryOperationStore implements OperationStore {
  final Map<String, Operation> _operations = {};

  @override
  Future<void> persist(Operation operation) async {
    if (_operations.containsKey(operation.id.value)) {
      throw DuplicateOperationException(operation.id);
    }
    _operations[operation.id.value] = operation;
  }

  @override
  Future<Operation?> findById(OperationId id) async {
    return _operations[id.value];
  }

  @override
  Future<List<Operation>> pending(UserScope scope) async {
    final ops = _operations.values
        .where((o) => o.scope == scope && o.state == OperationState.pending)
        .toList();
    ops.sort((a, b) => a.sequence.compareTo(b.sequence));
    return ops;
  }

  @override
  Future<void> updateState(OperationId id, OperationState state) async {
    final operation = _operations[id.value];
    if (operation == null) {
      throw OperationNotFoundException(id);
    }
    _operations[id.value] = operation.transitionTo(state);
  }

  @override
  Future<void> delete(OperationId id) async {
    _operations.remove(id.value);
  }

  @override
  Future<void> deleteByScope(UserScope scope) async {
    _operations.removeWhere((_, op) => op.scope == scope);
  }
}
