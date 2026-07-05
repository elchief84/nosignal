class SequenceNumber implements Comparable<SequenceNumber> {
  final int value;

  const SequenceNumber(this.value)
      : assert(value >= 0, 'SequenceNumber must be non-negative');

  static const SequenceNumber zero = SequenceNumber(0);

  SequenceNumber next() => SequenceNumber(value + 1);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SequenceNumber &&
          other.runtimeType == runtimeType &&
          other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  int compareTo(SequenceNumber other) => value.compareTo(other.value);

  @override
  String toString() => 'SequenceNumber($value)';
}
