import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';

void main() {
  group('HttpMethod', () {
    test('get should not be mutating', () {
      expect(HttpMethod.get.isMutating, false);
    });

    test('post, put, patch, delete should be mutating', () {
      expect(HttpMethod.post.isMutating, true);
      expect(HttpMethod.put.isMutating, true);
      expect(HttpMethod.patch.isMutating, true);
      expect(HttpMethod.delete.isMutating, true);
    });

    test('should have five values', () {
      expect(HttpMethod.values.length, 5);
    });
  });
}
