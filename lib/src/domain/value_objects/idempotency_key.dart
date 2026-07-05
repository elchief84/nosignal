class IdempotencyKey {
  final String value;

  const IdempotencyKey(this.value);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IdempotencyKey &&
          other.runtimeType == runtimeType &&
          other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'IdempotencyKey($value)';
}
