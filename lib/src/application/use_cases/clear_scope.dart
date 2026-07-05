import '../../domain/value_objects/user_scope.dart';
import '../../domain/repositories/operation_repository.dart';
import '../sync/sync_engine.dart';

abstract class ClearScope {
  Future<void> call(UserScope scope);
}

class ClearScopeImpl implements ClearScope {
  final OperationRepository _repository;
  final SyncEngine _syncEngine;

  const ClearScopeImpl(this._repository, this._syncEngine);

  @override
  Future<void> call(UserScope scope) async {
    await _syncEngine.clearScope(scope);
    await _repository.deleteByScope(scope);
  }
}
