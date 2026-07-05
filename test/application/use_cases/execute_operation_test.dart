import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/use_cases/execute_operation.dart';
import 'package:nosignal/src/application/sync/sync_engine.dart';
import 'package:nosignal/src/domain/repositories/operation_repository.dart';
import 'package:nosignal/src/domain/entities/operation.dart';
import 'package:nosignal/src/domain/events/operation_event.dart';
import 'package:nosignal/src/domain/failures/failure.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';
import 'package:nosignal/src/domain/value_objects/idempotency_key.dart';
import 'package:nosignal/src/domain/value_objects/timestamp.dart';
import 'package:nosignal/src/domain/value_objects/attempt_count.dart';
import 'package:nosignal/src/domain/value_objects/sequence_number.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';

class _InMemoryOperationRepository implements OperationRepository {
  final Map<String, Operation> _ops = {};

  @override
  Future<void> save(Operation operation) async {
    _ops[operation.id.value] = operation;
  }

  @override
  Future<Operation?> findById(OperationId id) async {
    return _ops[id.value];
  }

  @override
  Future<List<Operation>> pending(UserScope scope) async {
    final ops = _ops.values
        .where((o) => o.scope == scope && o.state == OperationState.pending)
        .toList();
    ops.sort((a, b) => a.sequence.compareTo(b.sequence));
    return ops;
  }

  @override
  Future<void> update(Operation operation) async {
    _ops[operation.id.value] = operation;
  }

  @override
  Future<void> deleteByScope(UserScope scope) async {
    _ops.removeWhere((_, op) => op.scope == scope);
  }
}

class _FakeSyncEngine implements SyncEngine {
  final List<OperationId> notifiedIds = [];
  bool started = false;
  bool stopped = false;
  final StreamController<OperationEvent> _eventController =
      StreamController<OperationEvent>.broadcast(sync: true);
  OperationRepository? _repo;

  void setRepo(OperationRepository repo) {
    _repo = repo;
  }

  @override
  Future<void> start() async {
    started = true;
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  Future<void> notifyNewOperation(OperationId id) async {
    notifiedIds.add(id);
    if (_repo != null) {
      final op = await _repo!.findById(id);
      if (op != null) {
        final syncing = op.transitionTo(OperationState.syncing);
        await _repo!.update(syncing);
        final confirmed = syncing.transitionTo(OperationState.confirmed);
        await _repo!.update(confirmed);
        _eventController.add(OperationCompleted(
          confirmed.id,
          const HttpResponse(statusCode: 200),
        ));
      }
    }
  }

  @override
  Future<void> syncScope(UserScope scope) async {}

  @override
  Future<void> clearScope(UserScope scope) async {}

  @override
  void addEvent(OperationEvent event) {
    _eventController.add(event);
  }

  @override
  Stream<OperationEvent> get events => _eventController.stream;
}

class _FailingSyncEngine implements SyncEngine {
  final List<OperationId> notifiedIds = [];
  final StreamController<OperationEvent> _eventController =
      StreamController<OperationEvent>.broadcast(sync: true);
  OperationRepository? _repo;

  // Inject repo so we can update state
  void setRepo(OperationRepository repo) {
    _repo = repo;
  }

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> notifyNewOperation(OperationId id) async {
    notifiedIds.add(id);
    // Update to syncing then failed to match real engine behavior
    if (_repo != null) {
      final op = await _repo!.findById(id);
      if (op != null) {
        final syncing = op.transitionTo(OperationState.syncing);
        await _repo!.update(syncing);
        final failed = syncing.transitionTo(OperationState.failed);
        await _repo!.update(failed);
      }
    }
    _eventController.add(OperationFailed(
      id,
      const NetworkUnavailable(),
    ));
  }

  @override
  Future<void> syncScope(UserScope scope) async {}

  @override
  Future<void> clearScope(UserScope scope) async {}

  @override
  void addEvent(OperationEvent event) {
    _eventController.add(event);
  }

  @override
  Stream<OperationEvent> get events => _eventController.stream;
}

void main() {
  group('ExecuteOperation', () {
    late OperationRepository repo;
    late _FakeSyncEngine syncEngine;
    late ExecuteOperation useCase;

    setUp(() {
      repo = _InMemoryOperationRepository();
      syncEngine = _FakeSyncEngine();
      syncEngine.setRepo(repo);
      useCase = ExecuteOperationImpl(repository: repo, syncEngine: syncEngine);
    });

    test('should create operation, persist it, and return success', () async {
      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
        headers: {'Content-Type': 'application/json'},
        body: [1, 2, 3],
      );

      final result = await useCase(request);

      expect(result, isA<OperationSuccess>());
      final success = result as OperationSuccess;
      expect(success.response.statusCode, 200);

      final saved = await repo.findById(success.operationId);
      expect(saved, isNotNull);
      expect(saved!.scope.value, 'user-1');
      expect(saved.request.method, HttpMethod.post);
      expect(saved.request.body, [1, 2, 3]);
    });

    test('should generate unique OperationIds', () async {
      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );

      final result1 = await useCase(request) as OperationSuccess;
      final result2 = await useCase(request) as OperationSuccess;

      expect(result1.operationId, isNot(equals(result2.operationId)));
    });

    test('should notify sync engine about new operation', () async {
      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );

      final result = await useCase(request) as OperationSuccess;

      expect(syncEngine.notifiedIds, contains(result.operationId));
    });

    test('should assign incremental sequence numbers', () async {
      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );

      final result1 = await useCase(request) as OperationSuccess;
      final result2 = await useCase(request) as OperationSuccess;

      final op1 = await repo.findById(result1.operationId);
      final op2 = await repo.findById(result2.operationId);

      expect(op1!.sequence.value, 0);
      expect(op2!.sequence.value, 1);
    });

    test('should generate idempotency key from operation id', () async {
      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );

      final result = await useCase(request) as OperationSuccess;
      final saved = await repo.findById(result.operationId);

      expect(saved!.idempotencyKey.value, equals(result.operationId.value));
    });

    test('should emit OperationCreated event', () async {
      final events = <OperationEvent>[];
      final sub = syncEngine.events.listen(events.add);

      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );

      await useCase(request);

      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      expect(events.whereType<OperationCreated>(), isNotEmpty);
    });

    test('should return failure when operation fails', () async {
      final failingEngine = _FailingSyncEngine();
      failingEngine.setRepo(repo);
      final failingUseCase = ExecuteOperationImpl(
        repository: repo,
        syncEngine: failingEngine,
      );
      const request = OperationRequest(
        scope: UserScope('user-1'),
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );

      final result = await failingUseCase(request);

      expect(result, isA<OperationFailure>());
      final failure = result as OperationFailure;
      expect(failure.failure, isA<NetworkUnavailable>());
    });
  });
}
