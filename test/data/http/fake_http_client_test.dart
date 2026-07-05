import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/data/http/http_client.dart';
import 'package:nosignal/src/data/http/fake_http_client.dart';
import 'package:nosignal/src/domain/value_objects/http_request.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';
import 'package:nosignal/src/domain/value_objects/http_method.dart';
import 'package:nosignal/src/domain/value_objects/endpoint.dart';

void main() {
  group('FakeHttpClient', () {
    late FakeHttpClient client;

    setUp(() {
      client = FakeHttpClient();
    });

    test('should return configured response for matching request', () async {
      const req = HttpRequest(
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );
      const res = HttpResponse(statusCode: 201);
      client.setResponse(req, res);

      final result = await client.send(req);
      expect(result.statusCode, 201);
    });

    test('should return default response for unmatched request', () async {
      const req = HttpRequest(
        method: HttpMethod.get,
        endpoint: Endpoint(path: '/users'),
      );

      final result = await client.send(req);
      expect(result.statusCode, 200);
      expect(result.body, isNull);
    });

    test('should throw exception when error is configured', () async {
      const req = HttpRequest(
        method: HttpMethod.get,
        endpoint: Endpoint(path: '/error'),
      );
      client.setError(req, Exception('Connection refused'));

      expect(
        () => client.send(req),
        throwsA(isA<Exception>()),
      );
    });

    test('should record sent requests', () async {
      const req1 = HttpRequest(
        method: HttpMethod.get,
        endpoint: Endpoint(path: '/users'),
      );
      const req2 = HttpRequest(
        method: HttpMethod.post,
        endpoint: Endpoint(path: '/users'),
      );
      client.setResponse(req1, const HttpResponse(statusCode: 200));
      client.setResponse(req2, const HttpResponse(statusCode: 201));

      await client.send(req1);
      await client.send(req2);

      final requests = client.sentRequests;
      expect(requests.length, 2);
      expect(requests[0].method, HttpMethod.get);
      expect(requests[1].method, HttpMethod.post);
    });
  });
}
