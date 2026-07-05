import 'dart:async';

import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';
import '../../domain/value_objects/http_response.dart';
import '../../domain/value_objects/http_method.dart';
import '../../domain/value_objects/http_request.dart';
import '../../domain/value_objects/idempotency_key.dart';
import '../../domain/events/operation_event.dart';
import '../../domain/entities/operation.dart';
import '../../domain/state/operation_state.dart';
import '../../domain/failures/failure.dart';
import '../../domain/repositories/operation_repository.dart';
import '../../domain/repositories/connectivity_repository.dart';
import '../../domain/repositories/cache_repository.dart';
import '../../data/http/http_client.dart';
import 'retry_policy.dart';
import 'conflict_resolver.dart';

abstract class SyncEngine {
  Future<void> start();
  Future<void> stop();
  Future<void> notifyNewOperation(OperationId id);
  Future<void> syncScope(UserScope scope);
  Future<void> clearScope(UserScope scope);
  void addEvent(OperationEvent event);
  Stream<OperationEvent> get events;
}

class SyncEngineImpl implements SyncEngine {
  final OperationRepository _repository;
  final ConnectivityRepository _connectivity;
  final HttpClient _httpClient;
  final RetryPolicy _retryPolicy;
  final ConflictResolver? _conflictResolver;
  final CacheRepository? _cacheRepository;
  final StreamController<OperationEvent> _eventController;

  final _activeScopes = <UserScope>{};
  final _syncingScopes = <UserScope>{};
  StreamSubscription<ConnectivityStatus>? _connectivitySub;
  bool _isRunning = false;

  SyncEngineImpl({
    required OperationRepository repository,
    required ConnectivityRepository connectivity,
    required HttpClient httpClient,
    required RetryPolicy retryPolicy,
    ConflictResolver? conflictResolver,
    CacheRepository? cacheRepository,
  })  : _repository = repository,
        _connectivity = connectivity,
        _httpClient = httpClient,
        _retryPolicy = retryPolicy,
        _conflictResolver = conflictResolver,
        _cacheRepository = cacheRepository,
        _eventController = StreamController<OperationEvent>.broadcast(sync: true);

  @override
  Stream<OperationEvent> get events => _eventController.stream;

  @override
  Future<void> start() async {
    _isRunning = true;
    _connectivitySub = _connectivity.statusChanges.listen(_onConnectivityChanged);
  }

  @override
  Future<void> stop() async {
    _isRunning = false;
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    // Note: _eventController is NOT closed here because
    // consumers may still be listening to the events stream.
    // It is the caller's responsibility to dispose the engine
    // when no listeners remain.
  }

  void close() {
    _eventController.close();
  }

  @override
  Future<void> notifyNewOperation(OperationId id) async {
    final op = await _repository.findById(id);
    if (op == null || !_isRunning) return;

    _activeScopes.add(op.scope);

    if (await _connectivity.isConnected && !_syncingScopes.contains(op.scope)) {
      await _syncScope(op.scope);
    }
  }

  void _onConnectivityChanged(ConnectivityStatus status) {
    if (status == ConnectivityStatus.online) {
      for (final scope in List<UserScope>.from(_activeScopes)) {
        if (!_syncingScopes.contains(scope)) {
          unawaited(_syncScope(scope));
        }
      }
    }
  }

  @override
  Future<void> syncScope(UserScope scope) async {
    _activeScopes.add(scope);
    await _syncScope(scope);
  }

  @override
  Future<void> clearScope(UserScope scope) async {
    _activeScopes.remove(scope);
  }

  @override
  void addEvent(OperationEvent event) {
    _eventController.add(event);
  }

  Future<void> _syncScope(UserScope scope) async {
    if (_syncingScopes.contains(scope)) return;
    _syncingScopes.add(scope);

    try {
      _eventController.add(SyncStarted(scope));

      final pending = await _repository.pending(scope);
      for (final op in pending) {
        await _processOperation(op);
      }
    } catch (_) {
      // Unexpected error: sync failed but don't crash
    } finally {
      _eventController.add(SyncCompleted(scope));
      _syncingScopes.remove(scope);

      // Clean up: remove scope if no more pending operations
      final remaining = await _repository.pending(scope);
      if (remaining.isEmpty) {
        _activeScopes.remove(scope);
      }
    }
  }

  Future<void> _processOperation(Operation operation) async {
    final request = _augmentRequest(operation.request, operation.idempotencyKey);
    final current = operation.transitionTo(OperationState.syncing).copyWith(request: request);
    await _repository.update(current);

    _eventController.add(OperationStateChanged(
      operationId: current.id,
      previousState: operation.state,
      newState: OperationState.syncing,
    ));

    if (current.request.method == HttpMethod.get) {
      await _processReadOperation(current);
      return;
    }

    try {
      final response = await _httpClient.send(current.request);

      if (response.isSuccess) {
        await _handleSuccess(current, response);
      } else if (response.isConflict) {
        await _handleConflict(current, response);
      } else if (_retryPolicy.isRetryableStatusCode(response.statusCode)) {
        await _handleRetryable(current, response);
      } else {
        await _handleFailure(current, response);
      }
    } catch (_) {
      await _handleRetryableError(current);
    }
  }

  HttpRequest _augmentRequest(HttpRequest request, IdempotencyKey key) {
    return HttpRequest(
      method: request.method,
      endpoint: request.endpoint,
      headers: {
        ...request.headers,
        'X-Idempotency-Key': key.value,
      },
      body: request.body,
    );
  }

  Future<void> _processReadOperation(Operation op) async {
    try {
      final response = await _httpClient.send(op.request);

      if (response.isSuccess) {
        await _cacheRepository?.store(op.request, response);
        await _handleSuccess(op, response);
      } else {
        await _handleFailure(op, response);
      }
    } catch (_) {
      final cached = await _cacheRepository?.lookup(op.request);
      if (cached != null) {
        final confirmed = op
            .transitionTo(OperationState.confirmed)
            .copyWith(lastResponse: cached);

        await _repository.update(confirmed);

        _eventController.add(OperationStateChanged(
          operationId: confirmed.id,
          previousState: OperationState.syncing,
          newState: OperationState.confirmed,
        ));
        _eventController.add(OperationCompleted(confirmed.id, cached));
      } else {
        final failed = op.transitionTo(OperationState.failed);

        await _repository.update(failed);

        _eventController.add(OperationStateChanged(
          operationId: failed.id,
          previousState: OperationState.syncing,
          newState: OperationState.failed,
        ));
        _eventController.add(OperationFailed(
          failed.id,
          const NetworkUnavailable(),
        ));
      }
    }
  }

  Future<void> _handleSuccess(Operation op, HttpResponse response) async {
    final confirmed = op
        .transitionTo(OperationState.confirmed)
        .copyWith(lastResponse: response);

    await _repository.update(confirmed);

    _eventController.add(OperationStateChanged(
      operationId: confirmed.id,
      previousState: OperationState.syncing,
      newState: OperationState.confirmed,
    ));
    _eventController.add(OperationCompleted(confirmed.id, response));
  }

  Future<void> _handleFailure(Operation op, HttpResponse response) async {
    final failed = op
        .transitionTo(OperationState.failed)
        .copyWith(lastResponse: response);

    await _repository.update(failed);

    _eventController.add(OperationStateChanged(
      operationId: failed.id,
      previousState: OperationState.syncing,
      newState: OperationState.failed,
    ));
    _eventController.add(OperationFailed(
      failed.id,
      ServerError(failed.id, response.statusCode, response),
    ));
  }

  Future<void> _handleRetryable(Operation op, HttpResponse response) async {
    if (_retryPolicy.shouldRetry(
        attempts: op.attempts.value, statusCode: response.statusCode)) {
      final delay = _retryPolicy.delayForAttempt(attempts: op.attempts.value);
      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }
      final pending =
          op.transitionTo(OperationState.pending).copyWith(
                lastResponse: response,
              );

      await _repository.update(pending);

      _eventController.add(OperationStateChanged(
        operationId: pending.id,
        previousState: OperationState.syncing,
        newState: OperationState.pending,
      ));
    } else {
      await _handleRetryExhausted(op, response);
    }
  }

  Future<void> _handleRetryableError(Operation op) async {
    if (_retryPolicy.shouldRetry(
        attempts: op.attempts.value, statusCode: 0)) {
      final delay = _retryPolicy.delayForAttempt(attempts: op.attempts.value);
      if (delay > Duration.zero) {
        await Future<void>.delayed(delay);
      }
      final pending = op.transitionTo(OperationState.pending);
      await _repository.update(pending);

      _eventController.add(OperationStateChanged(
        operationId: pending.id,
        previousState: OperationState.syncing,
        newState: OperationState.pending,
      ));
    } else {
      await _handleRetryExhausted(op, null);
    }
  }

  Future<void> _handleRetryExhausted(
      Operation op, HttpResponse? response) async {
    final failed = op
        .transitionTo(OperationState.failed)
        .copyWith(lastResponse: response);

    await _repository.update(failed);

    _eventController.add(OperationStateChanged(
      operationId: failed.id,
      previousState: OperationState.syncing,
      newState: OperationState.failed,
    ));
    _eventController.add(OperationFailed(
      failed.id,
      MaxRetriesExceeded(failed.id, lastResponse: response),
    ));
  }

  Future<void> _handleConflict(Operation op, HttpResponse response) async {
    final conflict =
        op.transitionTo(OperationState.conflict).copyWith(
              lastResponse: response,
            );

    _eventController.add(OperationStateChanged(
      operationId: conflict.id,
      previousState: OperationState.syncing,
      newState: OperationState.conflict,
    ));

    if (_conflictResolver == null) {
      final failed = conflict.transitionTo(OperationState.failed);
      await _repository.update(failed);

      _eventController.add(OperationStateChanged(
        operationId: failed.id,
        previousState: OperationState.conflict,
        newState: OperationState.failed,
      ));
      _eventController.add(OperationFailed(
        failed.id,
        ConflictUnresolved(failed.id, response),
      ));
      return;
    }

    final resolution = await _conflictResolver!.resolve(conflict, response);

    if (resolution is RetryResolution) {
      final retry = resolution.modified.transitionTo(OperationState.pending);
      await _repository.update(retry);

      _eventController.add(OperationStateChanged(
        operationId: retry.id,
        previousState: OperationState.conflict,
        newState: OperationState.pending,
      ));
    } else {
      final failed = conflict.transitionTo(OperationState.failed);
      await _repository.update(failed);

      _eventController.add(OperationStateChanged(
        operationId: failed.id,
        previousState: OperationState.conflict,
        newState: OperationState.failed,
      ));
      _eventController.add(OperationFailed(
        failed.id,
        ConflictUnresolved(failed.id, response),
      ));
    }
  }
}
