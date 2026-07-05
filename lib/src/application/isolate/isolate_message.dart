import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';

sealed class IsolateMessage {
  const IsolateMessage();
}

class SyncOperationMessage extends IsolateMessage {
  final OperationId operationId;

  const SyncOperationMessage(this.operationId);
}

class CancelOperationMessage extends IsolateMessage {
  final OperationId operationId;

  const CancelOperationMessage(this.operationId);
}

class SyncScopeMessage extends IsolateMessage {
  final UserScope scope;

  const SyncScopeMessage(this.scope);
}

class ClearScopeMessage extends IsolateMessage {
  final UserScope scope;

  const ClearScopeMessage(this.scope);
}

class ShutdownMessage extends IsolateMessage {
  const ShutdownMessage();
}

class OperationStateMessage extends IsolateMessage {
  final OperationId operationId;
  final String newState;

  const OperationStateMessage({
    required this.operationId,
    required this.newState,
  });
}
