import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'config.dart';

/// خدمة الموقع — إذن تدريجي:
/// 1) WhenInUse أولاً عند أول استخدام للخريطة/بالقرب مني.
/// 2) Always يُطلب فقط عند تفعيل "التنبيهات الذكية" صراحةً.
enum LocationPermissionState {
  granted,
  grantedWhileInUse,
  denied,
  deniedForever,
  servicesDisabled,
}

class UserPosition {
  final double lat;
  final double lng;
  const UserPosition(this.lat, this.lng);
  bool get isDefault =>
      lat == AppConfig.defaultLat && lng == AppConfig.defaultLng;
}

class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  UserPosition? _last;
  UserPosition? get lastKnown => _last;

  Future<LocationPermissionState> requestWhenInUse() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return LocationPermissionState.servicesDisabled;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    return switch (perm) {
      LocationPermission.always => LocationPermissionState.granted,
      LocationPermission.whileInUse =>
        LocationPermissionState.grantedWhileInUse,
      LocationPermission.deniedForever => LocationPermissionState.deniedForever,
      _ => LocationPermissionState.denied,
    };
  }

  /// يُستدعى فقط عند تفعيل التنبيهات الذكية.
  Future<LocationPermissionState> requestAlwaysForSmartAlerts() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return LocationPermissionState.servicesDisabled;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.whileInUse) {
      perm = await Geolocator.requestPermission();
    }
    return switch (perm) {
      LocationPermission.always => LocationPermissionState.granted,
      LocationPermission.whileInUse =>
        LocationPermissionState.grantedWhileInUse,
      LocationPermission.deniedForever => LocationPermissionState.deniedForever,
      _ => LocationPermissionState.denied,
    };
  }

  Future<UserPosition?> currentPosition() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      _last = UserPosition(pos.latitude, pos.longitude);
      return _last;
    } catch (_) {
      return _last ??
          const UserPosition(AppConfig.defaultLat, AppConfig.defaultLng);
    }
  }

  Future<String> reverseGeocodeLabel(double lat, double lng) async {
    try {
      final marks = await placemarkFromCoordinates(lat, lng);
      if (marks.isEmpty) return 'موقعك الحالي';
      final m = marks.first;
      final parts = [
        if ((m.subLocality ?? '').isNotEmpty) m.subLocality,
        if ((m.locality ?? '').isNotEmpty) m.locality,
      ];
      return parts.isEmpty ? 'موقعك الحالي' : parts.join('، ');
    } catch (_) {
      return 'موقعك الحالي';
    }
  }

  Future<void> openAppSettings() => Geolocator.openAppSettings();
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}

final locationPermissionProvider =
    StateProvider<LocationPermissionState?>((ref) => null);
final userPositionProvider = StateProvider<UserPosition?>((ref) => null);
