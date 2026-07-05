import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/value_objects/http_response.dart';

void main() {
  group('HttpResponse', () {
    test('should create with status code', () {
      const r = HttpResponse(statusCode: 200);
      expect(r.statusCode, 200);
    });

    test('isSuccess should be true for 2xx', () {
      expect(const HttpResponse(statusCode: 200).isSuccess, true);
      expect(const HttpResponse(statusCode: 201).isSuccess, true);
      expect(const HttpResponse(statusCode: 299).isSuccess, true);
    });

    test('isSuccess should be false for non-2xx', () {
      expect(const HttpResponse(statusCode: 199).isSuccess, false);
      expect(const HttpResponse(statusCode: 300).isSuccess, false);
      expect(const HttpResponse(statusCode: 400).isSuccess, false);
      expect(const HttpResponse(statusCode: 500).isSuccess, false);
    });

    test('isConflict should be true only for 409', () {
      expect(const HttpResponse(statusCode: 409).isConflict, true);
      expect(const HttpResponse(statusCode: 400).isConflict, false);
      expect(const HttpResponse(statusCode: 200).isConflict, false);
    });

    test('should support headers and body', () {
      const r = HttpResponse(
        statusCode: 200,
        headers: {'Content-Type': 'application/json'},
        body: [1, 2, 3],
      );
      expect(r.headers['Content-Type'], 'application/json');
      expect(r.body, [1, 2, 3]);
    });

    test('should default headers to empty and body to null', () {
      const r = HttpResponse(statusCode: 200);
      expect(r.headers, {});
      expect(r.body, isNull);
    });
  });
}
