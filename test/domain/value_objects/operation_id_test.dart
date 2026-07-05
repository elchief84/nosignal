import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/operation_id.dart';

void main() {
  group('OperationId', () {
    test('should create with value', () {
      const id = OperationId('abc-123');
      expect(id.value, 'abc-123');
    });

    test('should be equal when same value', () {
      expect(const OperationId('abc'), equals(const OperationId('abc')));
    });

    test('should not be equal when different value', () {
      expect(const OperationId('abc'), isNot(equals(const OperationId('def'))));
    });

    test('should have same hashCode for same value', () {
      expect(
        const OperationId('abc').hashCode,
        equals(const OperationId('abc').hashCode),
      );
    });
  });
}
