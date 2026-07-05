import 'http_client.dart';
import '../../domain/value_objects/http_request.dart';
import '../../domain/value_objects/http_response.dart';

class FakeHttpClient implements HttpClient {
  final Map<String, HttpResponse> _responses = {};
  final Map<String, Object> _errors = {};
  final HttpResponse _defaultResponse = const HttpResponse(statusCode: 200);
  final List<HttpRequest> _sentRequests = [];

  String _cacheKey(HttpRequest request) {
    return '${request.method.name}:${request.endpoint.path}';
  }

  void setResponse(HttpRequest request, HttpResponse response) {
    _responses[_cacheKey(request)] = response;
  }

  void setError(HttpRequest request, Object error) {
    _errors[_cacheKey(request)] = error;
  }

  List<HttpRequest> get sentRequests => List.unmodifiable(_sentRequests);

  @override
  Future<HttpResponse> send(HttpRequest request) async {
    _sentRequests.add(request);
    final key = _cacheKey(request);

    if (_errors.containsKey(key)) {
      throw _errors[key]!;
    }

    return _responses[key] ?? _defaultResponse;
  }
}
