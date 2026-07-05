import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nosignal/src/data/connectivity/connectivity_monitor.dart';
import 'package:nosignal/src/data/connectivity/fake_connectivity_monitor.dart';
import 'package:nosignal/src/domain/repositories/connectivity_repository.dart';

void main() {
  group('FakeConnectivityMonitor', () {
    late FakeConnectivityMonitor monitor;

    setUp(() {
      monitor = FakeConnectivityMonitor(initialStatus: ConnectivityStatus.online);
    });

    test('should report initial status via isConnected', () async {
      final online = await monitor.isConnected;
      expect(online, true);
    });

    test('should start as offline when configured', () async {
      final offline = FakeConnectivityMonitor(initialStatus: ConnectivityStatus.offline);
      final connected = await offline.isConnected;
      expect(connected, false);
    });

    test('setOnline should change status and emit event', () async {
      final future = monitor.statusChanges.first;
      monitor.setOnline(false);

      final emitted = await future;
      expect(emitted, ConnectivityStatus.offline);

      final connected = await monitor.isConnected;
      expect(connected, false);
    });

    test('setOnline to true should emit online', () async {
      final offline = FakeConnectivityMonitor(initialStatus: ConnectivityStatus.offline);
      final future = offline.statusChanges.first;
      offline.setOnline(true);

      final emitted = await future;
      expect(emitted, ConnectivityStatus.online);
    });

    test('statusChanges should emit only on actual change', () async {
      final emitted = <ConnectivityStatus>[];
      final sub = monitor.statusChanges.listen(emitted.add);

      monitor.setOnline(false);
      monitor.setOnline(false); // duplicate

      await Future<void>.delayed(const Duration(milliseconds: 50));

      await sub.cancel();

      expect(emitted.length, 1);
      expect(emitted[0], ConnectivityStatus.offline);
    });
  });
}
