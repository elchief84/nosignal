import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/sync/conflict_resolver.dart';
import 'package:nosignal/src/domain/entities/operation.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';
import 'package:nosignal/src/domain/value_objects/idempotency_key.dart';
import 'package:nosignal/src/domain/value_objects/timestamp.dart';
import 'package:nosignal/src/domain/value_objects/attempt_count.dart';
import 'package:nosignal/src/domain/value_objects/sequence_number.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';

Operation _createOperation({required String id}) {
  return Operation(
    id: OperationId(id),
    scope: const UserScope('user-1'),
    request: const HttpRequest(
      method: HttpMethod.post,
      endpoint: Endpoint(path: '/test'),
    ),
    state: OperationState.conflict,
    createdAt: Timestamp(DateTime.utc(2025, 1, 1)),
    sequence: const SequenceNumber(1),
    attempts: const AttemptCount(1),
    idempotencyKey: IdempotencyKey('key-$id'),
  );
}

void main() {
  group('ConflictResolution', () {
    test('RetryResolution should contain modified operation', () {
      final op = _createOperation(id: 'op-1');
      final modified = op.copyWith(
        request: const HttpRequest(
          method: HttpMethod.put,
          endpoint: Endpoint(path: '/test/updated'),
        ),
      );

      final resolution = RetryResolution(modified);

      expect(resolution.modified.request.endpoint.path, '/test/updated');
      expect(resolution.modified.id.value, 'op-1');
    });

    test('DiscardResolution should be creatable', () {
      const resolution = DiscardResolution();
      expect(resolution, isA<DiscardResolution>());
    });

    test('should support pattern matching on sealed class', () {
      final op = _createOperation(id: 'op-1');
      final resolution = RetryResolution(op);

      final nextState = switch (resolution) {
        RetryResolution() => OperationState.pending,
        DiscardResolution() => OperationState.failed,
      };

      expect(nextState, OperationState.pending);
    });

    test('DiscardResolution should map to failed state', () {
      const resolution = DiscardResolution();

      final nextState = switch (resolution) {
        RetryResolution() => OperationState.pending,
        DiscardResolution() => OperationState.failed,
      };

      expect(nextState, OperationState.failed);
    });
  });

  group('ConflictResolver', () {
    test('consumer-provided resolver should work', () async {
      final resolver = _FakeConflictResolver();
      final op = _createOperation(id: 'op-1');
      const response = HttpResponse(statusCode: 409);

      final result = await resolver.resolve(op, response);

      expect(result, isA<RetryResolution>());
    });

    test('consumer-provided resolver can return discard', () async {
      final resolver = _DiscardResolver();
      final op = _createOperation(id: 'op-1');
      const response = HttpResponse(statusCode: 409);

      final result = await resolver.resolve(op, response);

      expect(result, isA<DiscardResolution>());
    });
  });
}

class _FakeConflictResolver implements ConflictResolver {
  @override
  Future<ConflictResolution> resolve(
    Operation operation,
    HttpResponse response,
  ) async {
    return RetryResolution(operation);
  }
}

class _DiscardResolver implements ConflictResolver {
  @override
  Future<ConflictResolution> resolve(
    Operation operation,
    HttpResponse response,
  ) async {
    return const DiscardResolution();
  }
}
