import 'dart:async';

import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';
import '../../domain/events/operation_event.dart';
import '../../domain/repositories/operation_repository.dart';
import '../../domain/repositories/connectivity_repository.dart';
import '../../domain/repositories/cache_repository.dart';
import '../../data/http/http_client.dart';
import '../use_cases/execute_operation.dart';
import '../use_cases/cancel_operation.dart';
import '../use_cases/observe_operation.dart';
import '../use_cases/clear_scope.dart';
import '../sync/sync_engine.dart';
import '../sync/retry_policy.dart';
import '../sync/conflict_resolver.dart';
import '../isolate/isolate_controller.dart';
import '../isolate/isolate_message.dart';

abstract class NoSignal {
  Future<OperationResult> execute(OperationRequest request);
  Future<void> cancel(OperationId id);
  Stream<OperationEvent> observe({OperationId? id});
  Future<void> clearScope(UserScope scope);
  Future<void> dispose();
}

class NoSignalConfig {
  final OperationRepository repository;
  final ConnectivityRepository connectivity;
  final HttpClient httpClient;
  final RetryPolicy retryPolicy;
  final ConflictResolver? conflictResolver;
  final CacheRepository? cacheRepository;
  final IsolateController? isolateController;

  const NoSignalConfig({
    required this.repository,
    required this.connectivity,
    required this.httpClient,
    required this.retryPolicy,
    this.conflictResolver,
    this.cacheRepository,
    this.isolateController,
  });
}

class NoSignalImpl implements NoSignal {
  final ExecuteOperation _executeOperation;
  final CancelOperation _cancelOperation;
  final ObserveOperation _observeOperation;
  final ClearScope _clearScope;
  final SyncEngine _syncEngine;
  final IsolateController? _isolateController;
  StreamSubscription<OperationEvent>? _isolateSub;

  NoSignalImpl._({
    required ExecuteOperation executeOperation,
    required CancelOperation cancelOperation,
    required ObserveOperation observeOperation,
    required ClearScope clearScope,
    required SyncEngine syncEngine,
    IsolateController? isolateController,
  })  : _executeOperation = executeOperation,
        _cancelOperation = cancelOperation,
        _observeOperation = observeOperation,
        _clearScope = clearScope,
        _syncEngine = syncEngine,
        _isolateController = isolateController;

  factory NoSignalImpl({required NoSignalConfig config}) {
    final syncEngine = SyncEngineImpl(
      repository: config.repository,
      connectivity: config.connectivity,
      httpClient: config.httpClient,
      retryPolicy: config.retryPolicy,
      conflictResolver: config.conflictResolver,
      cacheRepository: config.cacheRepository,
    );
    return NoSignalImpl._(
      executeOperation: ExecuteOperationImpl(
        repository: config.repository,
        syncEngine: syncEngine,
      ),
      cancelOperation: CancelOperationImpl(config.repository, syncEngine),
      observeOperation: ObserveOperationImpl(syncEngine.events),
      clearScope: ClearScopeImpl(config.repository, syncEngine),
      syncEngine: syncEngine,
      isolateController: config.isolateController,
    );
  }

  Future<void> initialize() async {
    await _syncEngine.start();
    await _isolateController?.start();
    _isolateSub = _syncEngine.events.listen((event) {
      if (event is OperationStateChanged) {
        _isolateController
            ?.send(OperationStateMessage(
          operationId: event.operationId,
          newState: event.newState.name,
        ));
      }
    });
  }

  @override
  Future<OperationResult> execute(OperationRequest request) {
    return _executeOperation(request);
  }

  @override
  Future<void> cancel(OperationId id) {
    return _cancelOperation(id);
  }

  @override
  Stream<OperationEvent> observe({OperationId? id}) {
    return _observeOperation(operationId: id);
  }

  @override
  Future<void> clearScope(UserScope scope) {
    return _clearScope(scope);
  }

  @override
  Future<void> dispose() async {
    await _isolateSub?.cancel();
    await _syncEngine.stop();
    await _isolateController?.dispose();
  }
}
