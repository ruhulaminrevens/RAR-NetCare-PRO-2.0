import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'latency_probe.dart';
import 'live_meter.dart';

/// The live speed meter for this device: the notification on Android, the
/// tray on Windows, nothing elsewhere yet.
MeterControl platformMeter() =>
    Platform.isWindows ? DesktopTray.shared : LiveMeter();

/// "2026-12-14" in local time: the day a byte is counted under.
String dayKey(DateTime time) =>
    '${time.year}-${time.month.toString().padLeft(2, '0')}-'
    '${time.day.toString().padLeft(2, '0')}';

/// Turns running byte counters into speeds and today's totals.
class UsageCounter {
  UsageCounter({this.day = '', this.down = 0, this.up = 0});

  String day;
  int down;
  int up;
  double downRate = 0;
  double upRate = 0;
  int? _lastDown;
  int? _lastUp;
  DateTime? _lastAt;

  int get total => down + up;

  void sample(int receivedTotal, int sentTotal, DateTime now) {
    final today = dayKey(now);
    if (today != day) {
      day = today;
      down = 0;
      up = 0;
    }
    final lastDown = _lastDown;
    final lastUp = _lastUp;
    final lastAt = _lastAt;
    if (lastDown != null && lastUp != null && lastAt != null) {
      // Counters start again from zero when an adapter resets.
      final newDown = receivedTotal >= lastDown
          ? receivedTotal - lastDown
          : receivedTotal;
      final newUp = sentTotal >= lastUp ? sentTotal - lastUp : sentTotal;
      final seconds = math.max(
        0.001,
        now.difference(lastAt).inMilliseconds / 1000,
      );
      downRate = newDown / seconds;
      upRate = newUp / seconds;
      down += newDown;
      up += newUp;
    } else {
      downRate = 0;
      upRate = 0;
    }
    _lastDown = receivedTotal;
    _lastUp = sentTotal;
    _lastAt = now;
  }
}

/// A per-second speed as two short lines for a 32 px tray icon.
({String top, String bottom}) trayIconText(double bytesPerSecond) {
  final kilo = bytesPerSecond / 1024;
  if (kilo < 1000) {
    return (
      top: kilo < 10 ? kilo.toStringAsFixed(1) : kilo.round().toString(),
      bottom: 'KB/s',
    );
  }
  final mega = kilo / 1024;
  return (
    top: mega < 10 ? mega.toStringAsFixed(1) : mega.round().toString(),
    bottom: 'MB/s',
  );
}

/// The Windows tray meter: samples the network adapters every second, keeps
/// today's totals on this PC, and drives the tray icon and panel.
class DesktopTray extends ChangeNotifier implements MeterControl {
  DesktopTray({
    MethodChannel? channel,
    LiveMeterPlace? place,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? clock,
    LatencyProbe? latency,
  }) : latency = latency ?? LatencyProbe(),
       _channel = channel ?? const MethodChannel('netcare/tray'),
       place =
           place ??
           (Platform.isWindows ? LiveMeterPlace.tray : LiveMeterPlace.none),
       _preferences = preferences ?? SharedPreferences.getInstance,
       _clock = clock ?? DateTime.now;

  static final DesktopTray shared = DesktopTray();

  static const _onKey = 'tray_meter_on_v1';
  static const _closeKey = 'tray_close_to_tray_v1';
  static const _stripKey = 'tray_taskbar_speed_v1';
  static const _startupKey = 'tray_start_with_windows_v1';
  static const _dayKey = 'tray_usage_day_v1';
  static const _downKey = 'tray_usage_down_v1';
  static const _upKey = 'tray_usage_up_v1';

  final MethodChannel _channel;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _clock;

  /// Ping and packet loss, timed every few seconds while connected.
  final LatencyProbe latency;

  @override
  final LiveMeterPlace place;

  @override
  bool get supported => place == LiveMeterPlace.tray;

  final counter = UsageCounter();
  bool enabled = true;
  bool _closeToTray = true;
  bool _taskbarSpeed = true;
  bool _startWithSystem = true;
  bool panel = false;
  bool connected = false;
  String kind = '';
  bool bangla = false;
  bool _ready = false;
  Timer? _timer;
  int _ticks = 0;
  bool _ticking = false;

  @override
  bool get closeToTray => _closeToTray;

  @override
  bool get taskbarSpeed => _taskbarSpeed;

  @override
  bool get startWithSystem => _startWithSystem;

  bool get running => _timer != null;

  Future<void> init({required bool bangla}) async {
    if (!supported || _ready) return;
    _ready = true;
    this.bangla = bangla;
    _channel.setMethodCallHandler(_fromWindow);
    final prefs = await _preferences();
    enabled = prefs.getBool(_onKey) ?? true;
    _closeToTray = prefs.getBool(_closeKey) ?? true;
    _taskbarSpeed = prefs.getBool(_stripKey) ?? true;
    counter
      ..day = prefs.getString(_dayKey) ?? ''
      ..down = prefs.getInt(_downKey) ?? 0
      ..up = prefs.getInt(_upKey) ?? 0;
    await _call('closeToTray', {'on': _closeToTray});
    if (enabled) {
      _start();
      await _applyStartup(prefs.getBool(_startupKey) ?? true);
    } else {
      await _call('reveal');
    }
    notifyListeners();
  }

  /// Tells Windows to start the app in the tray at sign-in, or not to. The
  /// answer is false when the user turned it off in Windows Settings.
  Future<void> _applyStartup(bool on, {bool force = false}) async {
    try {
      _startWithSystem =
          await _channel.invokeMethod<bool>('startup', {
            'on': on,
            'force': force,
          }) ??
          on;
    } on PlatformException {
      _startWithSystem = false;
    } on MissingPluginException {
      _startWithSystem = false;
    }
  }

  void setLanguage(bool value) {
    bangla = value;
    if (running) unawaited(_tick());
  }

  void _start() {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    unawaited(_tick());
  }

  Future<void> _tick() async {
    // A slow answer from Windows must not let ticks pile up.
    if (_ticking) return;
    _ticking = true;
    try {
      await _tickOnce();
    } finally {
      _ticking = false;
    }
  }

  Future<void> _tickOnce() async {
    final map = await _callMap('counters');
    if (map == null) return;
    counter.sample(
      (map['down'] as num?)?.toInt() ?? 0,
      (map['up'] as num?)?.toInt() ?? 0,
      _clock(),
    );
    final wasConnected = connected;
    final oldKind = kind;
    connected = map['connected'] == true;
    kind = map['kind'] as String? ?? '';
    // A new or lost connection starts a fresh ping window.
    if (connected != wasConnected || kind != oldKind) latency.reset();
    _ticks += 1;
    // One small handshake every three seconds: about 1 KB a minute.
    if (connected && _ticks % 3 == 1) unawaited(_probe());
    if (_ticks % 15 == 0) await _saveUsage();
    if (!running) return;
    final icon = trayIconText(counter.downRate);
    await _call('update', {
      'tip': tooltip,
      'top': connected ? icon.top : '–',
      'bottom': connected ? icon.bottom : '',
      'open': bangla ? 'NetCare PRO খুলুন' : 'Open NetCare PRO',
      'off': bangla ? 'Tray থেকে সরান' : 'Remove from tray',
      'quit': bangla ? 'বন্ধ করুন (Quit)' : 'Quit',
      ...taskbarText,
    });
    notifyListeners();
  }

  Future<void> _probe() async {
    await latency.probe();
    notifyListeners();
  }

  /// The text shown on the taskbar beside the show-hidden-icons arrow: speed
  /// on the left, ping and loss on the right. Windows colours each part.
  Map<String, Object?> get taskbarText => {
    'strip': _taskbarSpeed,
    'down': '↓ ${connected ? '${liveBytes(counter.downRate)}/s' : '–'}',
    'up': '↑ ${connected ? '${liveBytes(counter.upRate)}/s' : '–'}',
    'ping': connected ? pingText(latency.ping) : '',
    'loss': connected ? '${lossText(latency.loss)} loss' : '',
    'pingTone': connected ? latency.pingTone.index : 0,
    'lossTone': connected ? latency.lossTone.index : 0,
  };

  /// "Ping 23 ms · Loss 0%", in the app's language.
  String get latencyLine {
    final ping = bangla ? 'পিং' : 'Ping';
    final loss = bangla ? 'লস' : 'Loss';
    return '$ping ${pingText(latency.ping)} · $loss ${lossText(latency.loss)}';
  }

  /// "Wi-Fi · Active" or "Offline", in the app's language.
  String get linkLabel {
    if (!connected) return bangla ? 'অফলাইন' : 'Offline';
    final state = bangla ? 'সক্রিয়' : 'Active';
    return kind.isEmpty ? state : '$kind · $state';
  }

  String get tooltip {
    final today = bangla ? 'আজ' : 'Today';
    final text =
        'RAR NetCare PRO\n'
        '↓ ${liveBytes(counter.downRate)}/s   ↑ ${liveBytes(counter.upRate)}/s\n'
        '${connected ? '$latencyLine\n' : ''}'
        '$linkLabel · $today ${liveBytes(counter.total)}';
    // Windows shows at most 127 characters.
    return text.length > 127 ? text.substring(0, 127) : text;
  }

  Future<void> _saveUsage() async {
    final prefs = await _preferences();
    await prefs.setString(_dayKey, counter.day);
    await prefs.setInt(_downKey, counter.down);
    await prefs.setInt(_upKey, counter.up);
  }

  Future<Object?> _fromWindow(MethodCall call) async {
    switch (call.method) {
      case 'panel':
        panel = true;
        notifyListeners();
        await _call('showPanel', {'width': 360, 'height': 384});
      case 'full':
        panel = false;
        notifyListeners();
      case 'off':
        await turnOff();
    }
    return null;
  }

  /// Leaves the tray panel and shows the whole app again.
  Future<void> openFull() async {
    panel = false;
    notifyListeners();
    await _call('restore');
  }

  @override
  Future<LiveUsage?> status() async {
    if (!supported) return null;
    return LiveUsage(
      enabled: enabled,
      running: running,
      notificationsAllowed: true,
      down: counter.down,
      up: counter.up,
    );
  }

  @override
  Future<LiveUsage?> turnOn({required bool bangla}) async {
    if (!supported) return null;
    this.bangla = bangla;
    enabled = true;
    final prefs = await _preferences();
    await prefs.setBool(_onKey, true);
    _start();
    await _applyStartup(prefs.getBool(_startupKey) ?? true);
    notifyListeners();
    return status();
  }

  @override
  Future<LiveUsage?> turnOff() async {
    if (!supported) return null;
    enabled = false;
    _timer?.cancel();
    _timer = null;
    panel = false;
    await (await _preferences()).setBool(_onKey, false);
    await _saveUsage();
    await _applyStartup(false);
    await _call('hide');
    notifyListeners();
    return status();
  }

  @override
  Future<void> setCloseToTray(bool on) async {
    if (!supported) return;
    _closeToTray = on;
    await (await _preferences()).setBool(_closeKey, on);
    await _call('closeToTray', {'on': on});
    notifyListeners();
  }

  @override
  Future<void> setStartWithSystem(bool on) async {
    if (!supported) return;
    await (await _preferences()).setBool(_startupKey, on);
    await _applyStartup(on, force: true);
    notifyListeners();
  }

  @override
  Future<void> setTaskbarSpeed(bool on) async {
    if (!supported) return;
    _taskbarSpeed = on;
    await (await _preferences()).setBool(_stripKey, on);
    if (running) await _tick();
    notifyListeners();
  }

  @override
  Future<bool> openNotificationSettings() async => false;

  @override
  Future<bool> openBackgroundSettings() async => false;

  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<Map<Object?, Object?>?> _callMap(String method) async {
    try {
      return await _channel.invokeMapMethod<Object?, Object?>(method);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
