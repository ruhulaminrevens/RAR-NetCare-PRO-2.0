import 'dart:io';

import 'package:flutter/services.dart';

/// Where the live speed meter shows on this device.
enum LiveMeterPlace {
  /// An ongoing notification in the phone's notification panel (Android).
  notification,

  /// An icon and a small panel in the Windows notification area.
  tray,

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

/// What the Settings card needs from a live speed meter, on any device.
abstract interface class MeterControl {
  LiveMeterPlace get place;
  bool get supported;
  Future<LiveUsage?> status();
  Future<LiveUsage?> turnOn({required bool bangla});
  Future<LiveUsage?> turnOff();
  Future<bool> openNotificationSettings();

  /// Phone only: the page where the phone lets this app start by itself.
  Future<bool> openBackgroundSettings();

  /// Desktop only: whether the meter starts by itself when the PC starts.
  bool get startWithSystem;
  Future<void> setStartWithSystem(bool on);

  /// Desktop only: whether closing the window keeps the meter in the tray.
  bool get closeToTray;
  Future<void> setCloseToTray(bool on);

  /// Desktop only: whether the speed also shows as text on the taskbar,
  /// beside the show-hidden-icons arrow.
  bool get taskbarSpeed;
  Future<void> setTaskbarSpeed(bool on);
}

/// Talks to the Android side of the live speed meter.
class LiveMeter implements MeterControl {
  LiveMeter({MethodChannel? channel, LiveMeterPlace? place})
    : _channel = channel ?? const MethodChannel('netcare/live_meter'),
      place = place ?? _defaultPlace();

  final MethodChannel _channel;
  @override
  final LiveMeterPlace place;

  static LiveMeterPlace _defaultPlace() =>
      Platform.isAndroid ? LiveMeterPlace.notification : LiveMeterPlace.none;

  @override
  bool get supported => place != LiveMeterPlace.none;

  @override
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
  @override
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

  @override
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

  @override
  Future<bool> openNotificationSettings() => _open('openNotificationSettings');

  @override
  Future<bool> openBackgroundSettings() => _open('openBackgroundSettings');

  Future<bool> _open(String page) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>(page) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  bool get startWithSystem => false;

  @override
  Future<void> setStartWithSystem(bool on) async {}

  @override
  bool get closeToTray => false;

  @override
  Future<void> setCloseToTray(bool on) async {}

  @override
  bool get taskbarSpeed => false;

  @override
  Future<void> setTaskbarSpeed(bool on) async {}
}
