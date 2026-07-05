import 'http_method.dart';
import 'endpoint.dart';

class HttpRequest {
  final HttpMethod method;
  final Endpoint endpoint;
  final Map<String, String> headers;
  final List<int>? body;

  const HttpRequest({
    required this.method,
    required this.endpoint,
    this.headers = const {},
    this.body,
  });
}
