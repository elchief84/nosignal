import 'dart:async';
import 'dart:isolate';

import 'isolate_message.dart';
import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';

abstract class IsolateController {
  Future<void> start();
  Future<void> send(IsolateMessage message);
  Stream<IsolateMessage> get responses;
  Future<void> dispose();
}

class IsolateControllerImpl implements IsolateController {
  Isolate? _isolate;
  ReceivePort? _receivePort;
  SendPort? _sendPort;
  final StreamController<IsolateMessage> _responseController =
      StreamController<IsolateMessage>.broadcast(sync: true);
  bool _started = false;

  @override
  Stream<IsolateMessage> get responses => _responseController.stream;

  @override
  Future<void> start() async {
    if (_started) return;
    _started = true;

    _receivePort = ReceivePort();

    _isolate = await Isolate.spawn(
      _workerEntryPoint,
      _receivePort!.sendPort,
    );

    final completer = Completer<SendPort>();
    _receivePort!.listen((dynamic data) {
      if (data is SendPort) {
        completer.complete(data);
      } else if (data is Map<String, dynamic>) {
        final message = _deserializeMessage(data);
        if (message != null) {
          _responseController.add(message);
        }
      }
    });

    _sendPort = await completer.future;
  }

  @override
  Future<void> send(IsolateMessage message) async {
    if (!_started || _sendPort == null) {
      throw StateError('IsolateController not started');
    }
    final data = _serializeMessage(message);
    _sendPort!.send(data);
  }

  @override
  Future<void> dispose() async {
    if (_sendPort != null) {
      _sendPort!.send(_serializeMessage(const ShutdownMessage()));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _sendPort = null;
    _receivePort?.close();
    _receivePort = null;
    _started = false;
    _responseController.close();
  }

  Map<String, dynamic> _serializeMessage(IsolateMessage message) {
    if (message is SyncOperationMessage) {
      return {
        'type': 'sync_operation',
        'operationId': message.operationId.value,
      };
    }
    if (message is CancelOperationMessage) {
      return {
        'type': 'cancel_operation',
        'operationId': message.operationId.value,
      };
    }
    if (message is ClearScopeMessage) {
      return {
        'type': 'clear_scope',
        'scope': message.scope.value,
      };
    }
    if (message is SyncScopeMessage) {
      return {
        'type': 'sync_scope',
        'scope': message.scope.value,
      };
    }
    if (message is ShutdownMessage) {
      return {'type': 'shutdown'};
    }
    return {'type': 'unknown'};
  }

  IsolateMessage? _deserializeMessage(Map<String, dynamic> data) {
    final type = data['type'] as String?;
    if (type == null) return null;

    switch (type) {
      case 'operation_state':
        return OperationStateMessage(
          operationId: OperationId(data['operationId'] as String),
          newState: data['newState'] as String,
        );
      case 'sync_completed':
        return OperationStateMessage(
          operationId: const OperationId(''),
          newState: 'completed',
        );
      default:
        return null;
    }
  }
}

void _workerEntryPoint(SendPort sendPort) {
  final receivePort = ReceivePort();
  sendPort.send(receivePort.sendPort);

  receivePort.listen((dynamic data) {
    if (data is Map<String, dynamic>) {
      final type = data['type'] as String?;
      if (type == 'shutdown') {
        receivePort.close();
        return;
      }

      // Simulate processing
      if (type == 'sync_operation' || type == 'cancel_operation') {
        final operationId = data['operationId'] as String;
        sendPort.send({
          'type': 'operation_state',
          'operationId': operationId,
          'newState': 'confirmed',
        });
      } else if (type == 'clear_scope') {
        // fire-and-forget
      } else if (type == 'sync_scope') {
        sendPort.send({
          'type': 'sync_completed',
          'scope': data['scope'],
        });
      }
    }
  });
}
