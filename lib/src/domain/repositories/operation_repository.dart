import '../entities/operation.dart';
import '../value_objects/operation_id.dart';
import '../value_objects/user_scope.dart';

abstract class OperationRepository {
  Future<void> save(Operation operation);
  Future<Operation?> findById(OperationId id);
  Future<List<Operation>> pending(UserScope scope);
  Future<void> update(Operation operation);
  Future<void> deleteByScope(UserScope scope);
}
