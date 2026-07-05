import '../value_objects/http_request.dart';
import '../value_objects/http_response.dart';

abstract class CacheRepository {
  Future<void> store(HttpRequest request, HttpResponse response);
  Future<HttpResponse?> lookup(HttpRequest request);
  Future<void> invalidate(HttpRequest request);
  Future<void> clear();
}
