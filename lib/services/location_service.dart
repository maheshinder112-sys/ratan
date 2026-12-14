import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Keeps the latest GPS position. While a game runs it uses an Android
/// foreground service, so location keeps coming even when the phone is locked.
class LocationService {
  LocationService._();
  static final instance = LocationService._();

  Position? last;
  StreamSubscription<Position>? _sub;
  final _ctrl = StreamController<Position>.broadcast();
  Stream<Position> get stream => _ctrl.stream;

  /// Returns null if OK, or a message to show.
  Future<String?> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Turn on Location (GPS) on your phone';
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.denied) return 'Location permission is required';
    if (p == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return 'Open Settings and allow Location for Hunt';
    }
    return null;
  }

  Future<Position?> current() async {
    try {
      last ??= await Geolocator.getLastKnownPosition();
    } catch (_) {}
    try {
      last = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 15));
    } catch (_) {}
    return last;
  }

  void start() {
    if (_sub != null) return;
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 10),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Hunt game in progress',
        notificationText: 'Your location is shared during the game',
        notificationIcon: AndroidResource(name: 'ic_stat_hunt', defType: 'drawable'),
        enableWakeLock: true,
      ),
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen((p) {
      last = p;
      _ctrl.add(p);
    }, onError: (_) {});
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}
