class AttemptCount {
  final int value;

  const AttemptCount(this.value)
      : assert(value >= 0, 'AttemptCount must be non-negative');

  static const AttemptCount zero = AttemptCount(0);

  AttemptCount increment() => AttemptCount(value + 1);

  @override
  String toString() => 'AttemptCount($value)';
}
