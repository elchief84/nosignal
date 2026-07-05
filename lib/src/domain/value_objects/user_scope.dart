class UserScope {
  final String value;

  const UserScope(this.value);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserScope &&
          other.runtimeType == runtimeType &&
          other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'UserScope($value)';
}
