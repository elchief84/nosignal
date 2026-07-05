import '../value_objects/operation_id.dart';
import '../value_objects/http_response.dart';
import '../value_objects/user_scope.dart';

sealed class Failure {
  const Failure();
}

class NetworkUnavailable extends Failure {
  const NetworkUnavailable();
}

class OperationNotFound extends Failure {
  final OperationId operationId;

  const OperationNotFound(this.operationId);
}

class OperationAlreadyExists extends Failure {
  final OperationId operationId;

  const OperationAlreadyExists(this.operationId);
}

class MaxRetriesExceeded extends Failure {
  final OperationId operationId;
  final HttpResponse? lastResponse;

  const MaxRetriesExceeded(this.operationId, {this.lastResponse});
}

class ConflictUnresolved extends Failure {
  final OperationId operationId;
  final HttpResponse response;

  const ConflictUnresolved(this.operationId, this.response);
}

class ServerError extends Failure {
  final OperationId operationId;
  final int statusCode;
  final HttpResponse response;

  const ServerError(this.operationId, this.statusCode, this.response);
}

class SerializationError extends Failure {
  final String message;

  const SerializationError(this.message);
}

class IsolateUnavailable extends Failure {
  const IsolateUnavailable();
}

class ScopeCleared extends Failure {
  final UserScope scope;

  const ScopeCleared(this.scope);
}
