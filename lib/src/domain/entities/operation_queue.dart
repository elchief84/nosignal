import '../value_objects/user_scope.dart';
import 'operation.dart';

class QueueDequeueResult {
  final Operation operation;
  final OperationQueue queue;

  const QueueDequeueResult({
    required this.operation,
    required this.queue,
  });
}

class OperationQueue {
  final UserScope scope;
  final List<Operation> operations;

  const OperationQueue({
    required this.scope,
    this.operations = const [],
  });

  bool get isEmpty => operations.isEmpty;
  bool get isNotEmpty => operations.isNotEmpty;
  int get length => operations.length;

  OperationQueue enqueue(Operation operation) {
    final newOperations = List<Operation>.from(operations);
    final insertIndex = newOperations.indexWhere(
      (o) => o.sequence.compareTo(operation.sequence) > 0,
    );
    if (insertIndex == -1) {
      newOperations.add(operation);
    } else {
      newOperations.insert(insertIndex, operation);
    }
    return OperationQueue(scope: scope, operations: newOperations);
  }

  Operation peek() {
    if (operations.isEmpty) {
      throw StateError('Cannot peek an empty queue');
    }
    return operations.first;
  }

  QueueDequeueResult dequeue() {
    if (operations.isEmpty) {
      throw StateError('Cannot dequeue from an empty queue');
    }
    return QueueDequeueResult(
      operation: operations.first,
      queue: OperationQueue(
        scope: scope,
        operations: operations.sublist(1),
      ),
    );
  }
}
