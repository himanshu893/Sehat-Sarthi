import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService {
  // Singleton pattern
  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;
  ConnectivityService._internal();

  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _connectionStatusController = StreamController<bool>.broadcast();

  Stream<bool> get connectionStatusStream => _connectionStatusController.stream;
  
  bool isInternetAvailable = true; // Default to true

  void initialize() {
    // Check initial status
    _connectivity.checkConnectivity().then(_updateStatus);

    // Listen to changes
    _connectivity.onConnectivityChanged.listen(_updateStatus);
  }

  void _updateStatus(List<ConnectivityResult> results) {
    bool hasConnection = results.any((result) => 
      result == ConnectivityResult.mobile || 
      result == ConnectivityResult.wifi || 
      result == ConnectivityResult.ethernet || 
      result == ConnectivityResult.vpn
    );

    if (hasConnection) {
      isInternetAvailable = true;
    } else {
      isInternetAvailable = false;
    }
    
    _connectionStatusController.add(isInternetAvailable);
  }

  void dispose() {
    _connectionStatusController.close();
  }
}
