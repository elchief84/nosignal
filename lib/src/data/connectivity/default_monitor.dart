import 'dart:async';
import 'dart:io';

import 'connectivity_monitor.dart';
import '../../domain/repositories/connectivity_repository.dart';

class DefaultMonitor extends ConnectivityMonitor {
  final Duration _checkInterval;
  final String _lookupHost;
  final StreamController<ConnectivityStatus> _controller;
  Timer? _timer;
  ConnectivityStatus _currentStatus = ConnectivityStatus.offline;
  bool _isStopped = false;

  DefaultMonitor({
    Duration checkInterval = const Duration(seconds: 5),
    String lookupHost = 'example.com',
  })  : _checkInterval = checkInterval,
        _lookupHost = lookupHost,
        _controller = StreamController<ConnectivityStatus>.broadcast() {
    _check();
    _timer = Timer.periodic(_checkInterval, (_) => _check());
  }

  ConnectivityStatus get currentStatus => _currentStatus;

  @override
  Stream<ConnectivityStatus> get statusChanges => _controller.stream;

  @override
  Future<bool> get isConnected async {
    if (_isStopped) return _currentStatus == ConnectivityStatus.online;
    try {
      final result = await InternetAddress.lookup(_lookupHost);
      if (_isStopped) return _currentStatus == ConnectivityStatus.online;
      final online = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      _updateStatus(
          online ? ConnectivityStatus.online : ConnectivityStatus.offline);
      return online;
    } catch (_) {
      _updateStatus(ConnectivityStatus.offline);
      return false;
    }
  }

  void stop() {
    _isStopped = true;
    _timer?.cancel();
    _timer = null;
    _controller.close();
  }

  void _check() {
    unawaited(isConnected);
  }

  void _updateStatus(ConnectivityStatus newStatus) {
    if (_isStopped) return;
    if (newStatus != _currentStatus) {
      _currentStatus = newStatus;
      _controller.add(newStatus);
    }
  }
}
