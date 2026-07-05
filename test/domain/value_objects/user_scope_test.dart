import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/user_scope.dart';

void main() {
  group('UserScope', () {
    test('should create with value', () {
      const scope = UserScope('user-1');
      expect(scope.value, 'user-1');
    });

    test('should be equal when same value', () {
      expect(const UserScope('u1'), equals(const UserScope('u1')));
    });

    test('should not be equal when different value', () {
      expect(const UserScope('u1'), isNot(equals(const UserScope('u2'))));
    });
  });
}
