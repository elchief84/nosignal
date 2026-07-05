import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/facade/nosignal.dart';
import 'package:nosignal/src/application/use_cases/execute_operation.dart';
import 'package:nosignal/src/application/sync/retry_policy.dart';
import 'package:nosignal/src/data/connectivity/fake_connectivity_monitor.dart';
import 'package:nosignal/src/data/http/fake_http_client.dart';
import 'package:nosignal/src/domain/repositories/operation_repository.dart';
import 'package:nosignal/src/domain/entities/operation.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';
import 'package:nosignal/src/domain/value_objects/idempotency_key.dart';
import 'package:nosignal/src/domain/value_objects/timestamp.dart';
import 'package:nosignal/src/domain/value_objects/attempt_count.dart';
import 'package:nosignal/src/domain/value_objects/sequence_number.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';
import 'package:nosignal/src/domain/events/operation_event.dart';
import 'package:nosignal/src/domain/repositories/connectivity_repository.dart';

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

void main() {
  group('NoSignal', () {
    late OperationRepository repo;
    late FakeConnectivityMonitor connectivity;
    late FakeHttpClient httpClient;
    late NoSignal nosignal;

    setUp(() {
      repo = _InMemoryOperationRepository();
      connectivity = FakeConnectivityMonitor(initialStatus: ConnectivityStatus.online);
      httpClient = FakeHttpClient();
    });

    Future<void> _createNoSignal() async {
      final config = NoSignalConfig(
        repository: repo,
        connectivity: connectivity,
        httpClient: httpClient,
        retryPolicy: const RetryPolicy(
          maxAttempts: 3,
          baseDelay: Duration.zero,
          strategy: BackoffStrategy.fixed,
        ),
      );
      nosignal = NoSignalImpl(config: config);
      await (nosignal as NoSignalImpl).initialize();
    }

    tearDown(() async {
      await nosignal.dispose();
    });

    group('execute', () {
      test('should create operation and return success', () async {
        const req = HttpRequest(
          method: HttpMethod.post,
          endpoint: Endpoint(path: '/users'),
        );
        httpClient.setResponse(req, const HttpResponse(statusCode: 201));

        await _createNoSignal();

        final result = await nosignal.execute(
          const OperationRequest(
            scope: UserScope('user-1'),
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/users'),
          ),
        );

        expect(result, isA<OperationSuccess>());
        final success = result as OperationSuccess;
        expect(success.response.statusCode, 201);

        final op = await repo.findById(success.operationId);
        expect(op!.state, OperationState.confirmed);
      });

      test('should return OperationPending when offline', () async {
        connectivity.setOnline(false);
        await _createNoSignal();

        final result = await nosignal.execute(
          const OperationRequest(
            scope: UserScope('user-1'),
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/users'),
          ),
        );

        expect(result, isA<OperationPending>());
        final pending = result as OperationPending;
        final op = await repo.findById(pending.operationId);
        expect(op!.state, OperationState.pending);
      });

      test('should handle multiple operations', () async {
        httpClient.setResponse(
          const HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/a')),
          const HttpResponse(statusCode: 201),
        );
        httpClient.setResponse(
          const HttpRequest(method: HttpMethod.post, endpoint: Endpoint(path: '/b')),
          const HttpResponse(statusCode: 201),
        );

        await _createNoSignal();

        final r1 = await nosignal.execute(
          const OperationRequest(
            scope: UserScope('user-1'),
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/a'),
          ),
        ) as OperationSuccess;
        final r2 = await nosignal.execute(
          const OperationRequest(
            scope: UserScope('user-1'),
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/b'),
          ),
        ) as OperationSuccess;

        expect(r1.operationId, isNot(equals(r2.operationId)));
        expect((await repo.findById(r1.operationId))!.state, OperationState.confirmed);
        expect((await repo.findById(r2.operationId))!.state, OperationState.confirmed);
      });
    });

    group('cancel', () {
      test('should cancel a pending operation', () async {
        connectivity.setOnline(false);
        await _createNoSignal();

        // Manually create a pending operation (execute would hang offline)
        final op = Operation(
          id: const OperationId('op-to-cancel'),
          scope: const UserScope('user-1'),
          request: const HttpRequest(
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/test'),
          ),
          state: OperationState.pending,
          createdAt: Timestamp(DateTime.now()),
          sequence: SequenceNumber.zero,
          attempts: AttemptCount.zero,
          idempotencyKey: const IdempotencyKey('key'),
        );
        await repo.save(op);

        await nosignal.cancel(const OperationId('op-to-cancel'));

        final found = await repo.findById(const OperationId('op-to-cancel'));
        expect(found!.state, OperationState.cancelled);
      });
    });

    group('observe', () {
      test('should emit events during execution', () async {
        const req = HttpRequest(
          method: HttpMethod.post,
          endpoint: Endpoint(path: '/users'),
        );
        httpClient.setResponse(req, const HttpResponse(statusCode: 200));

        await _createNoSignal();

        final events = <OperationEvent>[];
        final sub = nosignal.observe().listen(events.add);

        await nosignal.execute(
          const OperationRequest(
            scope: UserScope('user-1'),
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/users'),
          ),
        );

        await Future<void>.delayed(const Duration(milliseconds: 50));

        await sub.cancel();

        expect(events.whereType<OperationCompleted>(), isNotEmpty);
      });

      test('should filter events by operationId', () async {
        const req = HttpRequest(
          method: HttpMethod.post,
          endpoint: Endpoint(path: '/users'),
        );
        httpClient.setResponse(req, const HttpResponse(statusCode: 200));

        await _createNoSignal();

        final events = <OperationEvent>[];
        final sub = nosignal.observe().listen(events.add);

        final result = await nosignal.execute(
          const OperationRequest(
            scope: UserScope('user-1'),
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/users'),
          ),
        ) as OperationSuccess;

        await Future<void>.delayed(const Duration(milliseconds: 50));
        await sub.cancel();

        final opEvents = events
            .where((e) => e is OperationCompleted && e.operationId == result.operationId)
            .toList();
        expect(opEvents.length, 1);
      });
    });

    group('clearScope', () {
      test('should remove all operations for scope', () async {
        connectivity.setOnline(false);
        await _createNoSignal();

        final op1 = Operation(
          id: const OperationId('op-1'),
          scope: const UserScope('user-1'),
          request: const HttpRequest(
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/a'),
          ),
          state: OperationState.pending,
          createdAt: Timestamp(DateTime.now()),
          sequence: const SequenceNumber(0),
          attempts: AttemptCount.zero,
          idempotencyKey: const IdempotencyKey('key-1'),
        );
        final op2 = Operation(
          id: const OperationId('op-2'),
          scope: const UserScope('user-1'),
          request: const HttpRequest(
            method: HttpMethod.post,
            endpoint: Endpoint(path: '/b'),
          ),
          state: OperationState.pending,
          createdAt: Timestamp(DateTime.now()),
          sequence: const SequenceNumber(1),
          attempts: AttemptCount.zero,
          idempotencyKey: const IdempotencyKey('key-2'),
        );
        await repo.save(op1);
        await repo.save(op2);

        await nosignal.clearScope(const UserScope('user-1'));

        expect(await repo.findById(const OperationId('op-1')), isNull);
        expect(await repo.findById(const OperationId('op-2')), isNull);
      });
    });

    group('dispose', () {
      test('should stop engine and clean up', () async {
        await _createNoSignal();
        await nosignal.dispose();
        // Should not throw — just verifies cleanup works
      });
    });
  });
}
