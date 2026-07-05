import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/sequence_number.dart';

void main() {
  group('SequenceNumber', () {
    test('should create with value 0', () {
      const sn = SequenceNumber(0);
      expect(sn.value, 0);
    });

    test('should create with value > 0', () {
      const sn = SequenceNumber(5);
      expect(sn.value, 5);
    });

    test('should provide zero constant', () {
      expect(SequenceNumber.zero.value, 0);
    });

    test('next should increment by 1', () {
      const sn = SequenceNumber(3);
      expect(sn.next().value, 4);
    });

    test('should be equal when same value', () {
      expect(const SequenceNumber(1), equals(const SequenceNumber(1)));
    });

    test('should not be equal when different value', () {
      expect(const SequenceNumber(1), isNot(equals(const SequenceNumber(2))));
    });

    test('should compare values', () {
      const a = SequenceNumber(1);
      const b = SequenceNumber(5);
      expect(a.compareTo(b), lessThan(0));
      expect(b.compareTo(a), greaterThan(0));
      expect(a.compareTo(SequenceNumber(1)), 0);
    });

    test('should throw assertion error for negative value', () {
      expect(() => SequenceNumber(-1), throwsA(isA<AssertionError>()));
    });
  });
}
