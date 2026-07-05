import '../../domain/entities/operation.dart';
import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';
import '../../domain/state/operation_state.dart';

abstract class OperationStore {
  Future<void> persist(Operation operation);
  Future<Operation?> findById(OperationId id);
  Future<List<Operation>> pending(UserScope scope);
  Future<void> updateState(OperationId id, OperationState state);
  Future<void> delete(OperationId id);
  Future<void> deleteByScope(UserScope scope);
}
