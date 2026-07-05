import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/domain/state/operation_state.dart';

void main() {
  group('OperationState', () {
    test('isTerminal should be true for confirmed, failed, cancelled', () {
      expect(OperationState.confirmed.isTerminal, true);
      expect(OperationState.failed.isTerminal, true);
      expect(OperationState.cancelled.isTerminal, true);
    });

    test('isTerminal should be false for pending, syncing, conflict', () {
      expect(OperationState.pending.isTerminal, false);
      expect(OperationState.syncing.isTerminal, false);
      expect(OperationState.conflict.isTerminal, false);
    });

    test('isTransient should be true for pending, syncing, conflict', () {
      expect(OperationState.pending.isTransient, true);
      expect(OperationState.syncing.isTransient, true);
      expect(OperationState.conflict.isTransient, true);
    });

    test('isTransient should be false for confirmed, failed, cancelled', () {
      expect(OperationState.confirmed.isTransient, false);
      expect(OperationState.failed.isTransient, false);
      expect(OperationState.cancelled.isTransient, false);
    });

    group('canTransitionTo', () {
      test('pending can transition to syncing', () {
        expect(
          OperationState.pending.canTransitionTo(OperationState.syncing),
          true,
        );
      });

      test('pending can transition to cancelled', () {
        expect(
          OperationState.pending.canTransitionTo(OperationState.cancelled),
          true,
        );
      });

      test('pending cannot transition to confirmed', () {
        expect(
          OperationState.pending.canTransitionTo(OperationState.confirmed),
          false,
        );
      });

      test('pending cannot transition to failed', () {
        expect(
          OperationState.pending.canTransitionTo(OperationState.failed),
          false,
        );
      });

      test('pending cannot transition to conflict', () {
        expect(
          OperationState.pending.canTransitionTo(OperationState.conflict),
          false,
        );
      });

      test('pending cannot transition to itself', () {
        expect(
          OperationState.pending.canTransitionTo(OperationState.pending),
          false,
        );
      });

      test('syncing can transition to confirmed', () {
        expect(
          OperationState.syncing.canTransitionTo(OperationState.confirmed),
          true,
        );
      });

      test('syncing can transition to failed', () {
        expect(
          OperationState.syncing.canTransitionTo(OperationState.failed),
          true,
        );
      });

      test('syncing can transition to conflict', () {
        expect(
          OperationState.syncing.canTransitionTo(OperationState.conflict),
          true,
        );
      });

      test('syncing can transition to pending (retry)', () {
        expect(
          OperationState.syncing.canTransitionTo(OperationState.pending),
          true,
        );
      });

      test('syncing cannot transition to cancelled', () {
        expect(
          OperationState.syncing.canTransitionTo(OperationState.cancelled),
          false,
        );
      });

      test('conflict can transition to pending (resolved)', () {
        expect(
          OperationState.conflict.canTransitionTo(OperationState.pending),
          true,
        );
      });

      test('conflict can transition to failed (discard)', () {
        expect(
          OperationState.conflict.canTransitionTo(OperationState.failed),
          true,
        );
      });

      test('conflict cannot transition to confirmed', () {
        expect(
          OperationState.conflict.canTransitionTo(OperationState.confirmed),
          false,
        );
      });

      test('terminal states cannot transition', () {
        for (final state in OperationState.values) {
          expect(
            OperationState.confirmed.canTransitionTo(state),
            false,
            reason: 'confirmed should not transition to $state',
          );
          expect(
            OperationState.failed.canTransitionTo(state),
            false,
            reason: 'failed should not transition to $state',
          );
          expect(
            OperationState.cancelled.canTransitionTo(state),
            false,
            reason: 'cancelled should not transition to $state',
          );
        }
      });
    });
  });
}
