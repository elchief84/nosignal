import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/use_cases/observe_operation.dart';
import 'package:nosignal/src/domain/events/operation_event.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';

void main() {
  group('ObserveOperation', () {
    late StreamController<OperationEvent> eventController;
    late ObserveOperation useCase;

    setUp(() {
      eventController = StreamController<OperationEvent>.broadcast();
      useCase = ObserveOperationImpl(eventController.stream);
    });

    tearDown(() {
      eventController.close();
    });

    test('should receive all events when no operationId filter', () async {
      final events = <OperationEvent>[];
      final sub = useCase().listen(events.add);

      eventController
        ..add(const OperationCreated(OperationId('op-1')))
        ..add(const OperationCreated(OperationId('op-2')));

      await Future<void>.delayed(const Duration(milliseconds: 10));

      await sub.cancel();
      expect(events.length, 2);
    });

    test('should filter events by operationId', () async {
      final events = <OperationEvent>[];
      final sub = useCase(operationId: const OperationId('op-1')).listen(events.add);

      eventController
        ..add(const OperationCreated(OperationId('op-1')))
        ..add(const OperationCreated(OperationId('op-2')));

      await Future<void>.delayed(const Duration(milliseconds: 10));

      await sub.cancel();
      expect(events.length, 1);
      expect((events[0] as OperationCreated).operationId.value, 'op-1');
    });

    test('should filter OperationStateChanged by operationId', () async {
      final events = <OperationEvent>[];
      final sub = useCase(operationId: const OperationId('op-1')).listen(events.add);

      eventController.add(const OperationStateChanged(
        operationId: OperationId('op-1'),
        newState: OperationState.syncing,
      ));
      eventController.add(const OperationStateChanged(
        operationId: OperationId('op-2'),
        newState: OperationState.syncing,
      ));

      await Future<void>.delayed(const Duration(milliseconds: 10));

      await sub.cancel();
      expect(events.length, 1);
      expect((events[0] as OperationStateChanged).operationId.value, 'op-1');
    });

    test('should filter SyncStarted/SyncCompleted (scope events) to pass through', () async {
      final events = <OperationEvent>[];

      // No filter — sync events have no operationId, should pass through
      final sub = useCase().listen(events.add);

      eventController.add(const SyncStarted(UserScope('user-1')));

      await Future<void>.delayed(const Duration(milliseconds: 10));

      await sub.cancel();
      expect(events.length, 1);
      expect(events[0], isA<SyncStarted>());
    });
  });
}
