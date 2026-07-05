import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/timestamp.dart';

void main() {
  group('Timestamp', () {
    test('should create with DateTime value', () {
      final dt = DateTime(2025, 1, 15);
      final ts = Timestamp(dt);
      expect(ts.value, dt);
    });

    test('now should create current timestamp', () {
      final ts = Timestamp.now();
      expect(ts.value.isBefore(DateTime.now()) || ts.value.isAtSameMomentAs(DateTime.now()), true);
    });

    test('should be equal when same DateTime', () {
      final dt = DateTime.utc(2025, 1, 15);
      expect(Timestamp(dt), equals(Timestamp(dt)));
    });

    test('should not be equal when different DateTime', () {
      expect(
        Timestamp(DateTime.utc(2025, 1, 15)),
        isNot(equals(Timestamp(DateTime.utc(2025, 1, 16)))),
      );
    });
  });
}
