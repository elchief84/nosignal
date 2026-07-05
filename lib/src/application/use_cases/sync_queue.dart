import '../../domain/value_objects/user_scope.dart';
import '../sync/sync_engine.dart';

abstract class SyncQueue {
  Future<void> call(UserScope scope);
}

class SyncQueueImpl implements SyncQueue {
  final SyncEngine _syncEngine;

  const SyncQueueImpl(this._syncEngine);

  @override
  Future<void> call(UserScope scope) async {
    await _syncEngine.syncScope(scope);
  }
}
