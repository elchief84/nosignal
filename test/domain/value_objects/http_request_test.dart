import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';

void main() {
  group('HttpRequest', () {
    test('should create with method and endpoint', () {
      const req = HttpRequest(
        method: HttpMethod.get,
        endpoint: Endpoint(path: '/users'),
      );
      expect(req.method, HttpMethod.get);
      expect(req.endpoint.path, '/users');
    });

    test('should default headers to empty and body to null', () {
      const req = HttpRequest(
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );
      expect(req.headers, {});
      expect(req.body, isNull);
    });

    test('should support custom headers and body', () {
      const req = HttpRequest(
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
        headers: {'Authorization': 'Bearer token'},
        body: [1, 2, 3],
      );
      expect(req.headers['Authorization'], 'Bearer token');
      expect(req.body, [1, 2, 3]);
    });
  });
}
