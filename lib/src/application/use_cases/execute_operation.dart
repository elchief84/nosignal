import 'dart:async';
import 'dart:math';

import '../../domain/value_objects/user_scope.dart';
import '../../domain/value_objects/http_method.dart';
import '../../domain/value_objects/endpoint.dart';
import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/idempotency_key.dart';
import '../../domain/value_objects/http_request.dart';
import '../../domain/value_objects/timestamp.dart';
import '../../domain/value_objects/attempt_count.dart';
import '../../domain/value_objects/sequence_number.dart';
import '../../domain/value_objects/http_response.dart';
import '../../domain/state/operation_state.dart';
import '../../domain/entities/operation.dart';
import '../../domain/events/operation_event.dart';
import '../../domain/failures/failure.dart';
import '../../domain/repositories/operation_repository.dart';
import '../sync/sync_engine.dart';

class OperationRequest {
  final UserScope scope;
  final HttpMethod method;
  final Endpoint endpoint;
  final Map<String, String> headers;
  final List<int>? body;

  const OperationRequest({
    required this.scope,
    required this.method,
    required this.endpoint,
    this.headers = const {},
    this.body,
  });
}

sealed class OperationResult {
  const OperationResult();
}

class OperationSuccess extends OperationResult {
  final OperationId operationId;
  final HttpResponse response;

  const OperationSuccess(this.operationId, this.response);
}

class OperationFailure extends OperationResult {
  final OperationId operationId;
  final Failure failure;

  const OperationFailure(this.operationId, this.failure);
}

class OperationPending extends OperationResult {
  final OperationId operationId;

  const OperationPending(this.operationId);
}

abstract class ExecuteOperation {
  Future<OperationResult> call(OperationRequest request);
}

class ExecuteOperationImpl implements ExecuteOperation {
  final OperationRepository _repository;
  final SyncEngine _syncEngine;
  int _nextSequence = 0;

  ExecuteOperationImpl({
    required OperationRepository repository,
    required SyncEngine syncEngine,
  })  : _repository = repository,
        _syncEngine = syncEngine;

  String _generateId() {
    final rand = Random();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  Future<OperationResult> call(OperationRequest request) async {
    final id = _generateId();
    final operationId = OperationId(id);
    final sequence = SequenceNumber(_nextSequence++);

    final operation = Operation(
      id: operationId,
      scope: request.scope,
      request: HttpRequest(
        method: request.method,
        endpoint: request.endpoint,
        headers: request.headers,
        body: request.body,
      ),
      state: OperationState.pending,
      createdAt: Timestamp.now(),
      sequence: sequence,
      attempts: AttemptCount.zero,
      idempotencyKey: IdempotencyKey(id),
    );

    await _repository.save(operation);

    _syncEngine.addEvent(OperationCreated(operationId));

    final completer = Completer<OperationResult>();
    late StreamSubscription<OperationEvent> sub;

    sub = _syncEngine.events.listen((event) {
      if (event is OperationCompleted && event.operationId == operationId) {
        sub.cancel();
        completer.complete(OperationSuccess(operationId, event.response));
      } else if (event is OperationFailed && event.operationId == operationId) {
        sub.cancel();
        completer.complete(OperationFailure(operationId, event.failure));
      } else if (event is OperationStateChanged &&
          event.operationId == operationId &&
          event.newState == OperationState.cancelled) {
        sub.cancel();
        completer.complete(OperationPending(operationId));
      }
    });

    await _syncEngine.notifyNewOperation(operationId);

    // If the operation wasn't processed (offline), resolve immediately
    final updated = await _repository.findById(operationId);
    if (updated != null && updated.state == OperationState.pending) {
      sub.cancel();
      return OperationPending(operationId);
    }

    return completer.future;
  }
}
