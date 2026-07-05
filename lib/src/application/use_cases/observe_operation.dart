import '../../domain/value_objects/operation_id.dart';
import '../../domain/events/operation_event.dart';

abstract class ObserveOperation {
  Stream<OperationEvent> call({OperationId? operationId});
}

class ObserveOperationImpl implements ObserveOperation {
  final Stream<OperationEvent> _eventStream;

  const ObserveOperationImpl(this._eventStream);

  OperationId? _operationIdOf(OperationEvent event) {
    if (event is OperationCreated) return event.operationId;
    if (event is OperationStateChanged) return event.operationId;
    if (event is OperationCompleted) return event.operationId;
    if (event is OperationFailed) return event.operationId;
    return null;
  }

  @override
  Stream<OperationEvent> call({OperationId? operationId}) {
    if (operationId == null) {
      return _eventStream;
    }
    return _eventStream.where((event) {
      final eventOpId = _operationIdOf(event);
      return eventOpId == operationId;
    });
  }
}
