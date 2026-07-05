import 'dart:async';

import 'connectivity_monitor.dart';
import '../../domain/repositories/connectivity_repository.dart';

class FakeConnectivityMonitor extends ConnectivityMonitor {
  final StreamController<ConnectivityStatus> _controller;
  ConnectivityStatus _status;

  FakeConnectivityMonitor({ConnectivityStatus initialStatus = ConnectivityStatus.online})
      : _status = initialStatus,
        _controller = StreamController<ConnectivityStatus>.broadcast();

  ConnectivityStatus get currentStatus => _status;

  void setOnline(bool online) {
    final newStatus =
        online ? ConnectivityStatus.online : ConnectivityStatus.offline;
    if (newStatus != _status) {
      _status = newStatus;
      _controller.add(_status);
    }
  }

  @override
  Stream<ConnectivityStatus> get statusChanges => _controller.stream;

  @override
  Future<bool> get isConnected async =>
      _status == ConnectivityStatus.online;
}
