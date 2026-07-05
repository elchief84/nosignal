class Endpoint {
  final String path;
  final Map<String, String> queryParameters;

  const Endpoint({required this.path, this.queryParameters = const {}});

  @override
  String toString() => 'Endpoint($path)';
}
