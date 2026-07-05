class OperationId {
  final String value;

  const OperationId(this.value);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OperationId &&
          other.runtimeType == runtimeType &&
          other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'OperationId($value)';
}
