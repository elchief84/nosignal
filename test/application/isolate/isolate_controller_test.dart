import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/application/isolate/isolate_controller.dart';
import 'package:nosignal/src/application/isolate/isolate_message.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';

void main() {
  group('IsolateController', () {
    late IsolateController controller;
    late List<IsolateMessage> receivedResponses;
    StreamSubscription<IsolateMessage>? _sub;

    setUp(() {
      receivedResponses = [];
      controller = IsolateControllerImpl();
    });

    tearDown(() async {
      await _sub?.cancel();
      await controller.dispose();
    });

    Future<void> _startWithListener() async {
      await controller.start();
      _sub = controller.responses.listen(receivedResponses.add);
    }

    test('should start and dispose successfully', () async {
      await controller.start();
      expect(controller, isA<IsolateController>());
      await controller.dispose();
    });

    test('should send sync operation message and receive response', () async {
      await _startWithListener();

      await controller.send(
        const SyncOperationMessage(OperationId('op-1')),
      );

      // Wait for response
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(receivedResponses, isNotEmpty);
      final response = receivedResponses.first;
      expect(response, isA<OperationStateMessage>());
      final stateMsg = response as OperationStateMessage;
      expect(stateMsg.operationId.value, 'op-1');
    });

    test('should process multiple messages sequentially', () async {
      await _startWithListener();

      await controller.send(
        const SyncOperationMessage(OperationId('op-1')),
      );
      await controller.send(
        const SyncOperationMessage(OperationId('op-2')),
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));

      final stateMessages = receivedResponses
          .whereType<OperationStateMessage>()
          .toList();
      expect(stateMessages.length, 2);
      expect(stateMessages[0].operationId.value, 'op-1');
      expect(stateMessages[1].operationId.value, 'op-2');
    });

    test('should handle cancel operation message', () async {
      await _startWithListener();

      await controller.send(
        const CancelOperationMessage(OperationId('op-1')),
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(receivedResponses, isNotEmpty);
      expect(receivedResponses.first, isA<OperationStateMessage>());
    });

    test('should handle clear scope message', () async {
      await _startWithListener();

      await controller.send(
        const ClearScopeMessage(UserScope('user-1')),
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));

      // Clear scope is fire-and-forget, no response expected
    });

    test('should handle sync scope message', () async {
      await _startWithListener();

      await controller.send(
        const SyncScopeMessage(UserScope('user-1')),
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(receivedResponses, isNotEmpty);
    });

    test('should handle shutdown message gracefully', () async {
      await _startWithListener();

      await controller.send(const ShutdownMessage());

      await Future<void>.delayed(const Duration(milliseconds: 200));
    });

    test('should reject send before start', () async {
      expect(
        () => controller.send(const SyncOperationMessage(OperationId('op-1'))),
        throwsA(isA<StateError>()),
      );
    });
  });
}
