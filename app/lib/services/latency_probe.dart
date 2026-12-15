import 'dart:async';
import 'dart:io';

/// How a ping or loss reading feels: drives its colour on the taskbar and in
/// the tray panel.
enum LatencyTone { none, good, fair, poor }

/// Times one small connection to [host]; null when nothing came back in time.
typedef ConnectTimer = Future<Duration?> Function(String host);

/// A light, always-on ping: every few seconds it opens and closes one TCP
/// connection to a public resolver and keeps the last [window] results.
///
/// A plain ICMP ping needs extra rights on Windows and Android, so the time a
/// TCP handshake takes stands in for it. A handshake that does not finish in
/// time counts as a lost packet.
class LatencyProbe {
  LatencyProbe({ConnectTimer? connect, this.window = 20})
    : _connect = connect ?? _timeConnect;

  /// Cloudflare and Google answer on 443 almost everywhere, for free.
  static const hosts = ['1.1.1.1', '8.8.8.8'];
  static const timeout = Duration(milliseconds: 1500);

  final ConnectTimer _connect;
  final int window;
  final _results = <double?>[];
  int _host = 0;
  int _missesInRow = 0;
  bool _busy = false;

  /// The host being timed now.
  String get host => hosts[_host];

  /// Recent round trips in milliseconds; null marks a lost one.
  List<double?> get results => List.unmodifiable(_results);

  /// The middle of the last five answered probes, so one slow answer does not
  /// make the number jump.
  double? get ping {
    final answered = _results.whereType<double>().toList();
    if (answered.isEmpty) return null;
    final recent = answered.sublist(
      answered.length > 5 ? answered.length - 5 : 0,
    )..sort();
    return recent[recent.length ~/ 2];
  }

  /// Share of lost probes in the window, in percent; null until three probes
  /// have run.
  double? get loss {
    if (_results.length < 3) return null;
    final lost = _results.where((value) => value == null).length;
    return lost * 100 / _results.length;
  }

  /// The average change between neighbouring answered probes, in
  /// milliseconds; null until three probes have answered.
  double? get jitter {
    final answered = _results.whereType<double>().toList();
    if (answered.length < 3) return null;
    var sum = 0.0;
    for (var i = 1; i < answered.length; i++) {
      sum += (answered[i] - answered[i - 1]).abs();
    }
    return sum / (answered.length - 1);
  }

  LatencyTone get pingTone => pingToneOf(ping);
  LatencyTone get lossTone => lossToneOf(loss);

  /// Runs one probe unless one is still running.
  Future<void> probe() async {
    if (_busy) return;
    _busy = true;
    try {
      Duration? took;
      try {
        took = await _connect(host);
      } on Exception {
        took = null;
      }
      _results.add(took == null ? null : took.inMicroseconds / 1000);
      if (_results.length > window) _results.removeAt(0);
      if (took == null) {
        _missesInRow += 1;
        // A network that blocks one resolver should not read as 100% loss:
        // after five misses in a row, try the other one with a clean slate.
        if (_missesInRow >= 5) {
          _host = (_host + 1) % hosts.length;
          _missesInRow = 0;
          _results.clear();
        }
      } else {
        _missesInRow = 0;
      }
    } finally {
      _busy = false;
    }
  }

  /// Forgets the window, as after the connection changed or went down.
  void reset() {
    _results.clear();
    _missesInRow = 0;
  }

  static Future<Duration?> _timeConnect(String host) async {
    final watch = Stopwatch()..start();
    try {
      final socket = await Socket.connect(host, 443, timeout: timeout);
      watch.stop();
      socket.destroy();
      return watch.elapsed;
    } on SocketException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
}

LatencyTone pingToneOf(double? milliseconds) {
  if (milliseconds == null) return LatencyTone.none;
  if (milliseconds < 60) return LatencyTone.good;
  if (milliseconds < 150) return LatencyTone.fair;
  return LatencyTone.poor;
}

LatencyTone lossToneOf(double? percent) {
  if (percent == null) return LatencyTone.none;
  if (percent <= 0) return LatencyTone.good;
  if (percent < 10) return LatencyTone.fair;
  return LatencyTone.poor;
}

/// "23 ms", or "–" before the first answer.
String pingText(double? milliseconds) =>
    milliseconds == null ? '–' : '${milliseconds.round()} ms';

/// "0%", "5%", or "–" before three probes have run.
String lossText(double? percent) {
  if (percent == null) return '–';
  final rounded = percent.round();
  return '$rounded%';
}
