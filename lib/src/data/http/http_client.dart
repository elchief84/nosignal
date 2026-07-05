import '../../domain/value_objects/http_request.dart';
import '../../domain/value_objects/http_response.dart';

abstract class HttpClient {
  Future<HttpResponse> send(HttpRequest request);
}
