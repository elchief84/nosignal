import '../value_objects/operation_id.dart';
import '../value_objects/user_scope.dart';
import '../value_objects/http_request.dart';
import '../value_objects/http_response.dart';
import '../value_objects/idempotency_key.dart';
import '../value_objects/timestamp.dart';
import '../value_objects/attempt_count.dart';
import '../value_objects/sequence_number.dart';
import '../state/operation_state.dart';

class Operation {
  final OperationId id;
  final UserScope scope;
  final HttpRequest request;
  final OperationState state;
  final Timestamp createdAt;
  final SequenceNumber sequence;
  final AttemptCount attempts;
  final Timestamp? lastAttemptAt;
  final HttpResponse? lastResponse;
  final IdempotencyKey idempotencyKey;

  const Operation({
    required this.id,
    required this.scope,
    required this.request,
    required this.state,
    required this.createdAt,
    required this.sequence,
    required this.attempts,
    this.lastAttemptAt,
    this.lastResponse,
    required this.idempotencyKey,
  });

  Operation copyWith({
    OperationId? id,
    UserScope? scope,
    HttpRequest? request,
    OperationState? state,
    Timestamp? createdAt,
    SequenceNumber? sequence,
    AttemptCount? attempts,
    Timestamp? lastAttemptAt,
    HttpResponse? lastResponse,
    IdempotencyKey? idempotencyKey,
  }) {
    return Operation(
      id: id ?? this.id,
      scope: scope ?? this.scope,
      request: request ?? this.request,
      state: state ?? this.state,
      createdAt: createdAt ?? this.createdAt,
      sequence: sequence ?? this.sequence,
      attempts: attempts ?? this.attempts,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      lastResponse: lastResponse ?? this.lastResponse,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  Operation transitionTo(OperationState newState) {
    if (!state.canTransitionTo(newState)) {
      throw InvalidOperationStateTransition(
        operationId: id,
        from: state,
        to: newState,
      );
    }

    final shouldCountAttempt = newState == OperationState.syncing;

    return copyWith(
      state: newState,
      attempts: shouldCountAttempt ? attempts.increment() : attempts,
      lastAttemptAt: newState == OperationState.syncing ? Timestamp.now() : lastAttemptAt,
    );
  }

  @override
  String toString() => 'Operation(id: $id, state: $state)';
}

class InvalidOperationStateTransition implements Exception {
  final OperationId operationId;
  final OperationState from;
  final OperationState to;

  const InvalidOperationStateTransition({
    required this.operationId,
    required this.from,
    required this.to,
  });

  @override
  String toString() =>
      'InvalidOperationStateTransition(operationId: $operationId, from: $from, to: $to)';
}
