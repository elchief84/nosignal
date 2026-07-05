import '../value_objects/operation_id.dart';
import '../value_objects/user_scope.dart';
import '../value_objects/http_response.dart';
import '../state/operation_state.dart';
import '../failures/failure.dart';

sealed class OperationEvent {
  const OperationEvent();
}

class OperationCreated extends OperationEvent {
  final OperationId operationId;

  const OperationCreated(this.operationId);
}

class OperationStateChanged extends OperationEvent {
  final OperationId operationId;
  final OperationState? previousState;
  final OperationState newState;

  const OperationStateChanged({
    required this.operationId,
    this.previousState,
    required this.newState,
  });
}

class OperationCompleted extends OperationEvent {
  final OperationId operationId;
  final HttpResponse response;

  const OperationCompleted(this.operationId, this.response);
}

class OperationFailed extends OperationEvent {
  final OperationId operationId;
  final Failure failure;

  const OperationFailed(this.operationId, this.failure);
}

class SyncStarted extends OperationEvent {
  final UserScope scope;

  const SyncStarted(this.scope);
}

class SyncCompleted extends OperationEvent {
  final UserScope scope;

  const SyncCompleted(this.scope);
}
