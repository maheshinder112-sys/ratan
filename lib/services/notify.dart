import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Game alerts that reach the phone even when it is locked.
/// They vibrate and never ring, so a hiding player is not given away.
class Notify {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _id = 100;

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _p.initialize(
          const InitializationSettings(android: AndroidInitializationSettings('ic_stat_hunt')));
      await _p
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {}
  }

  static Future<void> show(String title, String body) async {
    try {
      if (!_ready) await init();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'hunt_alerts',
          'Game alerts',
          channelDescription: 'Pings, head start, zone and tags',
          importance: Importance.high,
          priority: Priority.high,
          playSound: false,
          enableVibration: true,
          icon: 'ic_stat_hunt',
          color: Color(0xFF5CC8FF),
        ),
      );
      await _p.show(_id++, title, body, details);
    } catch (_) {}
  }
}
