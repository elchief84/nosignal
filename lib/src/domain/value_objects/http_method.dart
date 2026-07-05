enum HttpMethod {
  get,
  post,
  put,
  patch,
  delete;

  bool get isMutating => this != get;
}
