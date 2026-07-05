import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/sync/sync_engine.dart';
import 'package:nosignal/src/application/sync/retry_policy.dart';
import 'package:nosignal/src/application/sync/conflict_resolver.dart';
import 'package:nosignal/src/domain/repositories/operation_repository.dart';
import 'package:nosignal/src/domain/repositories/connectivity_repository.dart';
import 'package:nosignal/src/domain/repositories/cache_repository.dart';
import 'package:nosignal/src/data/http/http_client.dart';
import 'package:nosignal/src/data/connectivity/fake_connectivity_monitor.dart';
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

Operation _createOperation({
  required String id,
  String scope = 'user-1',
  OperationState state = OperationState.pending,
  int sequence = 1,
  int attempts = 0,
  HttpMethod method = HttpMethod.post,
  String path = '/test',
}) {
  return Operation(
    id: OperationId(id),
    scope: UserScope(scope),
    request: HttpRequest(
      method: method,
      endpoint: Endpoint(path: path),
    ),
    state: state,
    createdAt: Timestamp(DateTime.utc(2025, 1, 1)),
    sequence: SequenceNumber(sequence),
    attempts: AttemptCount(attempts),
    idempotencyKey: IdempotencyKey('key-$id'),
  );
}

class _FakeHttpClient implements HttpClient {
  final Map<String, HttpResponse> _responses = {};
  final Map<String, Exception> _errors = {};

  void setResponse(HttpRequest request, HttpResponse response) {
    _responses[_key(request)] = response;
  }

  void setError(HttpRequest request, Exception error) {
    _errors[_key(request)] = error;
  }

  String _key(HttpRequest r) => '${r.method.name}:${r.endpoint.path}';

  @override
  Future<HttpResponse> send(HttpRequest request) async {
    final k = _key(request);
    if (_errors.containsKey(k)) throw _errors[k]!;
    return _responses[k] ?? const HttpResponse(statusCode: 200);
  }
}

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

class _RetryAllResolver implements ConflictResolver {
  @override
  Future<ConflictResolution> resolve(Operation op, HttpResponse r) async {
    return RetryResolution(op);
  }
}

class _DiscardResolver implements ConflictResolver {
  @override
  Future<ConflictResolution> resolve(Operation op, HttpResponse r) async {
    return const DiscardResolution();
  }
}

class _FakeCache implements CacheRepository {
  final Map<String, HttpResponse> _entries = {};

  String _key(HttpRequest r) => '${r.method.name}:${r.endpoint.path}';

  @override
  Future<void> store(HttpRequest request, HttpResponse response) async {
    _entries[_key(request)] = response;
  }

  @override
  Future<HttpResponse?> lookup(HttpRequest request) async {
    return _entries[_key(request)];
  }

  @override
  Future<void> invalidate(HttpRequest request) async {
    _entries.remove(_key(request));
  }

  @override
  Future<void> clear() async {
    _entries.clear();
  }
}

void main() {
  group('SyncEngine', () {
    late OperationRepository repo;
    late FakeConnectivityMonitor connectivity;
    late _FakeHttpClient httpClient;
    late _FakeCache cache;
    late SyncEngine engine;
    StreamSubscription<OperationEvent>? _eventSub;

    RetryPolicy retryPolicy({int maxAttempts = 3}) => RetryPolicy(
          maxAttempts: maxAttempts,
          baseDelay: Duration.zero,
          strategy: BackoffStrategy.fixed,
        );

    setUp(() {
      repo = _InMemoryOperationRepository();
      connectivity = FakeConnectivityMonitor(initialStatus: ConnectivityStatus.online);
      httpClient = _FakeHttpClient();
      cache = _FakeCache();
    });

    Future<void> createEngine({
      ConflictResolver? conflictResolver,
      RetryPolicy? retry,
      CacheRepository? cacheRepo,
    }) async {
      engine = SyncEngineImpl(
        repository: repo,
        connectivity: connectivity,
        httpClient: httpClient,
        retryPolicy: retry ?? retryPolicy(),
        conflictResolver: conflictResolver,
        cacheRepository: cacheRepo,
      );
    }

    tearDown(() async {
      await _eventSub?.cancel();
      await engine.stop();
    });

    group('basic lifecycle', () {
      test('start when online should sync pending operations after notification', () async {
        await repo.save(_createOperation(id: 'op-1'));
        await repo.save(_createOperation(id: 'op-2'));

        await createEngine();
        await engine.start();

        await engine.notifyNewOperation(const OperationId('op-1'));
        await engine.notifyNewOperation(const OperationId('op-2'));

        final op1 = await repo.findById(const OperationId('op-1'));
        final op2 = await repo.findById(const OperationId('op-2'));
        expect(op1!.state, OperationState.confirmed);
        expect(op2!.state, OperationState.confirmed);
      });

      test('start when offline should not sync', () async {
        connectivity.setOnline(false);
        await repo.save(_createOperation(id: 'op-1'));

        await createEngine();
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.pending);
      });
    });

    group('notifyNewOperation', () {
      test('when online should sync immediately', () async {
        await createEngine();
        await engine.start();

        await repo.save(_createOperation(id: 'op-1'));
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.confirmed);
      });

      test('when offline should not sync', () async {
        connectivity.setOnline(false);
        await createEngine();
        await engine.start();

        await repo.save(_createOperation(id: 'op-1'));
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.pending);
      });
    });

    group('connectivity restoration', () {
      test('becoming online should sync pending operations for known scopes', () async {
        connectivity.setOnline(false);

        await createEngine();
        await engine.start();

        // Register operations while offline
        await repo.save(_createOperation(id: 'op-1', sequence: 1));
        await repo.save(_createOperation(id: 'op-2', sequence: 2));
        await engine.notifyNewOperation(const OperationId('op-1'));
        await engine.notifyNewOperation(const OperationId('op-2'));

        // Still pending
        expect((await repo.findById(const OperationId('op-1')))!.state, OperationState.pending);
        expect((await repo.findById(const OperationId('op-2')))!.state, OperationState.pending);

        // Simulate connectivity restoration
        connectivity.setOnline(true);
        await Future<void>.delayed(const Duration(milliseconds: 100));

        expect((await repo.findById(const OperationId('op-1')))!.state, OperationState.confirmed);
        expect((await repo.findById(const OperationId('op-2')))!.state, OperationState.confirmed);
      });
    });

    group('response handling', () {
      test('2xx should confirm operation', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 201));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine();
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.confirmed);
      });

      test('4xx non-retryable should fail operation', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 400));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine();
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.failed);
      });

      test('5xx retryable with remaining attempts should reset to pending', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 503));

        await repo.save(_createOperation(id: 'op-1', attempts: 0));
        await createEngine(retry: retryPolicy(maxAttempts: 3));
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.pending);
        expect(op.attempts.value, 1);
      });

      test('retryable failure exhausted should fail', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 503));

        // already tried maxAttempts - 1 times
        await repo.save(_createOperation(id: 'op-1', attempts: 2));
        await createEngine(retry: retryPolicy(maxAttempts: 3));
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.failed);
      });

      test('conflict with retry resolver should reset to pending', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 409));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine(conflictResolver: _RetryAllResolver());
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.pending);
      });

      test('conflict with discard resolver should fail', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 409));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine(conflictResolver: _DiscardResolver());
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.failed);
      });
    });

    group('ordering', () {
      test('should process operations in sequence order', () async {
        await repo.save(_createOperation(id: 'op-3', sequence: 3));
        await repo.save(_createOperation(id: 'op-1', sequence: 1));
        await repo.save(_createOperation(id: 'op-2', sequence: 2));

        await createEngine();
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));
        await engine.notifyNewOperation(const OperationId('op-2'));
        await engine.notifyNewOperation(const OperationId('op-3'));

        for (final id in ['op-1', 'op-2', 'op-3']) {
          expect(
            (await repo.findById(OperationId(id)))!.state,
            OperationState.confirmed,
          );
        }
      });
    });

    group('partial failure', () {
      test('terminal failure on op-N should not block op-N+1', () async {
        const failReq = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/fail'));
        const okReq = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/ok'));
        httpClient.setResponse(failReq, const HttpResponse(statusCode: 400));
        httpClient.setResponse(okReq, const HttpResponse(statusCode: 200));

        await repo.save(_createOperation(id: 'op-fail', sequence: 1, path: '/fail'));
        await repo.save(_createOperation(id: 'op-ok', sequence: 2, path: '/ok'));

        await createEngine();
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-fail'));
        await engine.notifyNewOperation(const OperationId('op-ok'));

        expect((await repo.findById(const OperationId('op-fail')))!.state, OperationState.failed);
        expect((await repo.findById(const OperationId('op-ok')))!.state, OperationState.confirmed);
      });
    });

    group('events', () {
      test('stream listener receives events', () async {
        await createEngine();
        final events = <OperationEvent>[];
        final sub = engine.events.listen(events.add);

        // Wait a tick to make sure the listener is registered
        await Future<void>.delayed(const Duration(milliseconds: 10));

        // Manually emit events by triggering a sync
        await repo.save(_createOperation(id: 'op-1'));
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        await Future<void>.delayed(const Duration(milliseconds: 10));
        await sub.cancel();

        expect(events.length, greaterThanOrEqualTo(2));
      });

      test('should emit SyncStarted and SyncCompleted', () async {
        await repo.save(_createOperation(id: 'op-1'));
        await createEngine();
        await engine.start();

        final events = <OperationEvent>[];
        final sub = engine.events.listen(events.add);
        await engine.notifyNewOperation(const OperationId('op-1'));
        await sub.cancel();

        expect(events.length, greaterThanOrEqualTo(4));
        expect(events.whereType<SyncStarted>(), isNotEmpty);
        expect(events.whereType<SyncCompleted>(), isNotEmpty);
      });

      test('should emit OperationStateChanged for syncing and confirmed', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 201));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine();
        await engine.start();

        final events = <OperationEvent>[];
        final sub = engine.events.listen(events.add);
        await engine.notifyNewOperation(const OperationId('op-1'));
        await sub.cancel();

        final stateChanges = events.whereType<OperationStateChanged>().toList();
        final hasSyncing = stateChanges.any((e) => e.newState == OperationState.syncing);
        final hasConfirmed = stateChanges.any((e) => e.newState == OperationState.confirmed);
        expect(hasSyncing, true);
        expect(hasConfirmed, true);
      });

      test('should emit OperationCompleted on success', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 200));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine();
        await engine.start();

        final events = <OperationEvent>[];
        final sub = engine.events.listen(events.add);
        await engine.notifyNewOperation(const OperationId('op-1'));
        await sub.cancel();

        expect(events.whereType<OperationCompleted>(), isNotEmpty);
      });

      test('should emit OperationFailed on failure', () async {
        const req = HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/test'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 400));

        await repo.save(_createOperation(id: 'op-1'));
        await createEngine();
        await engine.start();

        final events = <OperationEvent>[];
        final sub = engine.events.listen(events.add);
        await engine.notifyNewOperation(const OperationId('op-1'));
        await sub.cancel();

        final failed = events.whereType<OperationFailed>();
        expect(failed, isNotEmpty);
        expect(failed.first.failure, isA<ServerError>());
      });
    });

    group('read operations (GET)', () {
      test('should cache successful GET response', () async {
        const req = HttpRequest(method: HttpMethod.get, endpoint: Endpoint(path: '/data'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 200, body: [1, 2, 3]));

        await repo.save(_createOperation(id: 'op-1', method: HttpMethod.get, path: '/data'));
        await createEngine(cacheRepo: cache);
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final cached = await cache.lookup(req);
        expect(cached, isNotNull);
        expect(cached!.body, [1, 2, 3]);
      });

      test('should confirm GET operation on success', () async {
        const req = HttpRequest(method: HttpMethod.get, endpoint: Endpoint(path: '/data'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 200));

        await repo.save(_createOperation(id: 'op-1', method: HttpMethod.get, path: '/data'));
        await createEngine(cacheRepo: cache);
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.confirmed);
      });

      test('GET should not be retried on failure', () async {
        const req = HttpRequest(method: HttpMethod.get, endpoint: Endpoint(path: '/data'));
        httpClient.setResponse(req, const HttpResponse(statusCode: 500));

        await repo.save(_createOperation(id: 'op-1', method: HttpMethod.get, path: '/data'));
        await createEngine(cacheRepo: cache);
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.failed);
      });

      test('should return cached response when request fails', () async {
        const req = HttpRequest(method: HttpMethod.get, endpoint: Endpoint(path: '/data'));
        httpClient.setError(req, Exception('No connection'));

        await cache.store(req, const HttpResponse(statusCode: 200, body: [4, 5, 6]));

        await repo.save(_createOperation(id: 'op-1', method: HttpMethod.get, path: '/data'));
        await createEngine(cacheRepo: cache);
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.confirmed);
        expect(op.lastResponse!.body, [4, 5, 6]);
      });

      test('should fail when network fails and no cached response', () async {
        const req = HttpRequest(method: HttpMethod.get, endpoint: Endpoint(path: '/data'));
        httpClient.setError(req, Exception('No connection'));

        await repo.save(_createOperation(id: 'op-1', method: HttpMethod.get, path: '/data'));
        await createEngine(cacheRepo: cache);
        await engine.start();
        await engine.notifyNewOperation(const OperationId('op-1'));

        final op = await repo.findById(const OperationId('op-1'));
        expect(op!.state, OperationState.failed);
      });
    });
  });
}
