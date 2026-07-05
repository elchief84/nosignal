import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/attempt_count.dart';

void main() {
  group('AttemptCount', () {
    test('should create with value 0', () {
      const ac = AttemptCount(0);
      expect(ac.value, 0);
    });

    test('should create with value > 0', () {
      const ac = AttemptCount(3);
      expect(ac.value, 3);
    });

    test('should provide zero constant', () {
      expect(AttemptCount.zero.value, 0);
    });

    test('increment should add 1', () {
      const ac = AttemptCount(1);
      expect(ac.increment().value, 2);
    });

    test('should throw assertion error for negative value', () {
      expect(() => AttemptCount(-1), throwsA(isA<AssertionError>()));
    });
  });
}
