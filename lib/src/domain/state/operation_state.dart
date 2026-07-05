enum OperationState {
  pending,
  syncing,
  confirmed,
  failed,
  cancelled,
  conflict;

  bool get isTerminal =>
      this == OperationState.confirmed ||
      this == OperationState.failed ||
      this == OperationState.cancelled;

  bool get isTransient =>
      this == OperationState.pending ||
      this == OperationState.syncing ||
      this == OperationState.conflict;

  static const Map<OperationState, Set<OperationState>> _validTransitions = {
    OperationState.pending: {
      OperationState.syncing,
      OperationState.cancelled,
    },
    OperationState.syncing: {
      OperationState.confirmed,
      OperationState.failed,
      OperationState.conflict,
      OperationState.pending,
    },
    OperationState.conflict: {
      OperationState.pending,
      OperationState.failed,
    },
  };

  bool canTransitionTo(OperationState next) {
    if (isTerminal) return false;
    return _validTransitions[this]?.contains(next) ?? false;
  }
}
