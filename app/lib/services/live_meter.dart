import 'dart:io';

import 'package:flutter/services.dart';

/// Where the live speed meter shows on this device.
enum LiveMeterPlace {
  /// An ongoing notification in the phone's notification panel (Android).
  notification,

  /// Not available on this device yet.
  none,
}

/// The meter's state and today's data use, as the device reports it.
class LiveUsage {
  const LiveUsage({
    required this.enabled,
    required this.running,
    required this.notificationsAllowed,
    required this.down,
    required this.up,
  });

  factory LiveUsage.fromMap(Map<Object?, Object?> map) => LiveUsage(
    enabled: map['enabled'] == true,
    running: map['running'] == true,
    notificationsAllowed: map['notifications'] != false,
    down: (map['down'] as num?)?.toInt() ?? 0,
    up: (map['up'] as num?)?.toInt() ?? 0,
  );

  final bool enabled;
  final bool running;
  final bool notificationsAllowed;

  /// Bytes downloaded and uploaded today while the meter was on.
  final int down;
  final int up;

  int get total => down + up;
}

/// 1536 -> "1.50 KB". Uses 1024 steps, as phones do on their data screens.
String liveBytes(num value) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var amount = value.toDouble();
  var unit = 0;
  while (amount >= 1000 && unit < units.length - 1) {
    amount /= 1024;
    unit += 1;
  }
  final digits = unit == 0 || amount >= 100
      ? 0
      : amount >= 10
      ? 1
      : 2;
  return '${amount.toStringAsFixed(digits)} ${units[unit]}';
}

/// Talks to the device side of the live speed meter.
class LiveMeter {
  LiveMeter({MethodChannel? channel, LiveMeterPlace? place})
    : _channel = channel ?? const MethodChannel('netcare/live_meter'),
      place = place ?? _defaultPlace();

  final MethodChannel _channel;
  final LiveMeterPlace place;

  static LiveMeterPlace _defaultPlace() =>
      Platform.isAndroid ? LiveMeterPlace.notification : LiveMeterPlace.none;

  bool get supported => place != LiveMeterPlace.none;

  Future<LiveUsage?> status() async {
    if (!supported) return null;
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>('status');
      return map == null ? null : LiveUsage.fromMap(map);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Asks for notification access where the phone needs it, then starts the
  /// meter. Returns the state afterwards.
  Future<LiveUsage?> turnOn({required bool bangla}) async {
    if (!supported) return null;
    try {
      await _channel.invokeMethod<void>('requestNotifications');
      await _channel.invokeMethod<bool>('start', {'bangla': bangla});
    } on PlatformException {
      // The status below shows what happened.
    } on MissingPluginException {
      return null;
    }
    return status();
  }

  Future<LiveUsage?> turnOff() async {
    if (!supported) return null;
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // The status below shows what happened.
    } on MissingPluginException {
      return null;
    }
    return status();
  }

  /// Keeps the notification's words in the app's language.
  Future<void> setLanguage(bool bangla) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('language', {'bangla': bangla});
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<bool> openNotificationSettings() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('openNotificationSettings') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
