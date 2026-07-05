import 'dart:io' as io;

import 'http_client.dart';
import '../../domain/value_objects/http_request.dart';
import '../../domain/value_objects/http_response.dart';

class DefaultHttpClient implements HttpClient {
  final io.HttpClient _client;

  DefaultHttpClient({
    io.HttpClient? client,
    Duration timeout = const Duration(seconds: 30),
  }) : _client = client ?? io.HttpClient() {
    _client.connectionTimeout = timeout;
  }

  @override
  Future<HttpResponse> send(HttpRequest request) async {
    Uri uri;
    if (request.endpoint.path.startsWith('http://') ||
        request.endpoint.path.startsWith('https://')) {
      uri = Uri.parse(request.endpoint.path);
      if (request.endpoint.queryParameters.isNotEmpty) {
        uri = uri.replace(queryParameters: request.endpoint.queryParameters);
      }
    } else {
      throw ArgumentError(
        'Endpoint path must be a full URL (e.g. https://api.example.com/users). '
        'Got: ${request.endpoint.path}',
      );
    }

    final ioRequest = await _client.openUrl(request.method.name, uri);

    for (final entry in request.headers.entries) {
      ioRequest.headers.set(entry.key, entry.value);
    }

    if (request.body != null) {
      ioRequest.add(request.body!);
    }

    final ioResponse = await ioRequest.close();

    final bodyBytes = await ioResponse.fold<List<int>>(
      <int>[],
      (prev, chunk) => prev..addAll(chunk),
    );

    final responseHeaders = <String, String>{};
    ioResponse.headers.forEach((key, values) {
      responseHeaders[key] = values.join(', ');
    });

    return HttpResponse(
      statusCode: ioResponse.statusCode,
      headers: responseHeaders,
      body: bodyBytes,
    );
  }
}
