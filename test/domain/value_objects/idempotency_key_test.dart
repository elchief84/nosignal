import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/idempotency_key.dart';

void main() {
  group('IdempotencyKey', () {
    test('should create with value', () {
      const key = IdempotencyKey('key-123');
      expect(key.value, 'key-123');
    });

    test('should be equal when same value', () {
      expect(const IdempotencyKey('k1'), equals(const IdempotencyKey('k1')));
    });

    test('should not be equal when different value', () {
      expect(const IdempotencyKey('k1'), isNot(equals(const IdempotencyKey('k2'))));
    });
  });
}
