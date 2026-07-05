import '../../domain/value_objects/operation_id.dart';
import '../../domain/state/operation_state.dart';
import '../../domain/events/operation_event.dart';
import '../../domain/repositories/operation_repository.dart';
import '../../domain/failures/failure.dart';
import '../sync/sync_engine.dart';

abstract class CancelOperation {
  Future<void> call(OperationId operationId);
}

class CancelOperationImpl implements CancelOperation {
  final OperationRepository _repository;
  final SyncEngine _syncEngine;

  const CancelOperationImpl(this._repository, this._syncEngine);

  @override
  Future<void> call(OperationId operationId) async {
    final operation = await _repository.findById(operationId);
    if (operation == null) {
      throw OperationNotFound(operationId);
    }
    final cancelled = operation.transitionTo(OperationState.cancelled);
    await _repository.update(cancelled);

    _syncEngine.addEvent(OperationStateChanged(
      operationId: cancelled.id,
      previousState: operation.state,
      newState: OperationState.cancelled,
    ));
  }
}
