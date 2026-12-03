import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'api_service.dart';
import 'location_service.dart';

/// خدمة Geofencing / التنبيهات الذكية.
///
/// آلية موفّرة للبطارية: Significant location change عبر stream بمسافة
/// دنيا، وعند كل انتقال يُرسل heartbeat للباكند الذي يطبّق محرك
/// مكافحة الإزعاج (ساعات هدوء، حد يومي، 4 ساعات بين التنبيهات،
/// عدم تكرار نفس المتجر خلال 7 أيام) — انظر POST /geo/heartbeat.
class GeofenceService {
  GeofenceService._();
  static final GeofenceService instance = GeofenceService._();

  StreamSubscription<Position>? _sub;
  bool _running = false;
  bool get isRunning => _running;

  Future<bool> startSmartAlerts() async {
    final perm = await LocationService.instance.requestAlwaysForSmartAlerts();
    if (perm != LocationPermissionState.granted) return false;
    if (_running) return true;
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 200, // significant change فقط — توفير بطارية
      ),
    ).listen(_onPosition, onError: (_) {});
    _running = true;
    return true;
  }

  Future<void> stopSmartAlerts() async {
    await _sub?.cancel();
    _sub = null;
    _running = false;
  }

  Future<void> _onPosition(Position pos) async {
    try {
      await ApiService.instance.geoHeartbeat(pos.latitude, pos.longitude);
    } catch (_) {
      // فشل الـ heartbeat لا يوقف التتبع؛ يُعاد المحاولة عند الانتقال التالي.
    }
  }

  /// نبضة يدوية واحدة (عند فتح التطبيق أو تحديث الموقع).
  Future<void> sendHeartbeatNow() async {
    final pos = await LocationService.instance.currentPosition();
    if (pos == null || pos.isDefault) return;
    try {
      await ApiService.instance.geoHeartbeat(pos.lat, pos.lng);
    } catch (_) {}
  }
}

final geofenceRunningProvider = StateProvider<bool>((ref) => false);
