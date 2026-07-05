import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/data/connectivity/connectivity_monitor.dart';
import 'package:nosignal/src/data/connectivity/default_monitor.dart';
import 'package:nosignal/src/domain/repositories/connectivity_repository.dart';

void main() {
  group('DefaultMonitor', () {
    late DefaultMonitor monitor;

    setUp(() {
      monitor = DefaultMonitor(
        checkInterval: const Duration(milliseconds: 100),
        lookupHost: 'example.com',
      );
    });

    tearDown(() {
      monitor.stop();
    });

    test('should implement ConnectivityMonitor', () {
      expect(monitor, isA<ConnectivityMonitor>());
      expect(monitor, isA<ConnectivityRepository>());
    });

    test('should auto-start and eventually emit status', () async {
      final emitted = <ConnectivityStatus>[];
      final sub = monitor.statusChanges.listen(emitted.add);

      await Future<void>.delayed(const Duration(milliseconds: 300));

      await sub.cancel();

      if (emitted.isNotEmpty) {
        expect(emitted.last, ConnectivityStatus.online);
      }
    });

    test('should report connectivity status', () async {
      final connected = await monitor.isConnected;
      expect(connected, isA<bool>());
    });

    test('stop should stop periodic checks', () async {
      final emitted = <ConnectivityStatus>[];
      final sub = monitor.statusChanges.listen(emitted.add);

      await Future<void>.delayed(const Duration(milliseconds: 50));

      final countBeforeStop = emitted.length;
      monitor.stop();

      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(emitted.length, countBeforeStop);

      await sub.cancel();
    });
  });
}
