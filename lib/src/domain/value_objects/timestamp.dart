class Timestamp {
  final DateTime value;

  const Timestamp(this.value);

  factory Timestamp.now() => Timestamp(DateTime.now());

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Timestamp &&
          other.runtimeType == runtimeType &&
          other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'Timestamp($value)';
}
