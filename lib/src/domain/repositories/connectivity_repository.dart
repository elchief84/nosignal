enum ConnectivityStatus { online, offline }

abstract class ConnectivityRepository {
  Stream<ConnectivityStatus> get statusChanges;
  Future<bool> get isConnected;
}
