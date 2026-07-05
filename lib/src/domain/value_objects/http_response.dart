class HttpResponse {
  final int statusCode;
  final Map<String, String> headers;
  final List<int>? body;

  const HttpResponse({
    required this.statusCode,
    this.headers = const {},
    this.body,
  });

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  bool get isConflict => statusCode == 409;
}
