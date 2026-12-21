import 'package:flutter/material.dart';
import '../models/ride_info.dart';
import '../services/ride_history_service.dart';
import '../providers/auth_provider.dart';

class RideHistoryProvider with ChangeNotifier {
  final RideHistoryService _rideHistoryService;

  List<RideInfo> _rides = [];
  bool _isLoading = false;
  String? _error;
  bool _isInitialized = false;
  bool _disposed = false;

  RideHistoryProvider(AuthProvider authProvider)
      : _rideHistoryService = RideHistoryService(authProvider);

  List<RideInfo> get rides => _rides;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isInitialized => _isInitialized;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> loadRideHistory() async {
    if (_disposed || _isLoading) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final rides = await _rideHistoryService.getRideHistory();
      if (_disposed) return;
      _rides = rides;
      _isInitialized = true;
    } catch (e) {
      if (!_disposed) _error = e.toString();
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }
}
