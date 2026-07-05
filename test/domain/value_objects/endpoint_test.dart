import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';

void main() {
  group('Endpoint', () {
    test('should create with path', () {
      const ep = Endpoint(path: '/api/v1/users');
      expect(ep.path, '/api/v1/users');
    });

    test('should default queryParameters to empty', () {
      const ep = Endpoint(path: '/users');
      expect(ep.queryParameters, {});
    });

    test('should support query parameters', () {
      const ep = Endpoint(
        path: '/users',
        queryParameters: {'page': '1', 'limit': '10'},
      );
      expect(ep.queryParameters['page'], '1');
      expect(ep.queryParameters['limit'], '10');
    });
  });
}
