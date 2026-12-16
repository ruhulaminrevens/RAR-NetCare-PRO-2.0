import 'dart:io';

/// Reads nearby Wi-Fi networks on Windows with the built-in `netsh wlan`
/// command, and answers in the same shape as the Android diagnostics
/// channel so the Nearby screen works the same on both.
class WindowsWifi {
  WindowsWifi({Future<ProcessResult> Function(String, List<String>)? run})
    : _run = run ?? ((exe, args) => Process.run(exe, args));

  final Future<ProcessResult> Function(String, List<String>) _run;
  WindowsWifiLink? _link;

  /// Answers the Android channel's method names used by the Nearby screen.
  Future<Object?> call(String method, [Object? arguments]) async {
    switch (method) {
      case 'snapshot':
        return _snapshot();
      case 'nearby':
        return _nearby();
      case 'requestLocation':
      case 'openAppSettings':
      case 'openLocationSettings':
        // Windows 11 asks for location access before apps may list Wi-Fi.
        try {
          await _run('explorer.exe', ['ms-settings:privacy-location']);
          return true;
        } on ProcessException {
          return false;
        }
      case 'openWifiSettings':
        return _open('ms-settings:network-wifi');
      case 'openNetworkSettings':
        // Windows 11 lists every adapter here, with a button to enable it.
        return _open('ms-settings:network-advancedsettings');
      default:
        return null;
    }
  }

  /// Opens a page of the Windows Settings app, where the user can switch
  /// Wi-Fi on; apps may not switch the radio themselves.
  Future<bool> _open(String page) async {
    try {
      await _run('explorer.exe', [page]);
      return true;
    } on ProcessException {
      return false;
    }
  }

  Future<String> _netsh(List<String> args) async {
    try {
      final result = await _run('netsh', ['wlan', ...args]);
      return '${result.stdout}\n${result.stderr}';
    } on ProcessException {
      // Without netsh there is no Wi-Fi service to ask.
      return 'There is no wireless interface on the system.';
    }
  }

  Future<Map<String, Object?>> _snapshot() async {
    final text = await _netsh(['show', 'interfaces']);
    final state = netshState(text);
    _link = state == NetshState.ok ? parseNetshInterfaces(text) : null;
    return {
      'wifiOn': state != NetshState.noAdapter,
      'noAdapter': state == NetshState.noAdapter,
      'location': true,
      'locationOn': state != NetshState.needsLocation,
    };
  }

  Future<Map<String, Object?>> _nearby() async {
    final text = await _netsh(['show', 'networks', 'mode=bssid']);
    if (netshState(text) != NetshState.ok) return {'networks': const []};
    final link = _link;
    final networks = parseNetshNetworks(text);
    return {
      'frequency': link?.frequency,
      'widthKnown': false,
      'networks': [
        for (final ap in networks)
          {
            'ssid': ap.ssid,
            'rssi': ap.rssi,
            'frequency': ap.frequency,
            if (link?.bssid != null && ap.bssid == link!.bssid)
              'role': 'connected',
          },
      ],
    };
  }
}

/// What a `netsh wlan` reply says about whether Wi-Fi can be read.
enum NetshState { ok, noAdapter, needsLocation }

NetshState netshState(String text) {
  // Windows 11 names its location settings page in every language.
  if (text.contains('ms-settings:privacy-location')) {
    return NetshState.needsLocation;
  }
  final lower = text.toLowerCase();
  if (lower.contains('no wireless interface') ||
      lower.contains('wlan autoconfig service') ||
      lower.contains('wlansvc')) {
    return NetshState.noAdapter;
  }
  return NetshState.ok;
}

/// One access point from `netsh wlan show networks mode=bssid`.
class WindowsAccessPoint {
  const WindowsAccessPoint({
    required this.ssid,
    required this.bssid,
    required this.rssi,
    required this.frequency,
  });

  final String? ssid;
  final String bssid;
  final int? rssi;
  final int? frequency;
}

/// The connected network from `netsh wlan show interfaces`.
class WindowsWifiLink {
  const WindowsWifiLink({this.ssid, this.bssid, this.frequency, this.rssi});

  final String? ssid;
  final String? bssid;
  final int? frequency;
  final int? rssi;
}

final _line = RegExp(r'^\s*([^:]+?)\s*:\s?(.*)$');
final _mac = RegExp(r'^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$');
// Rates carry a unit in brackets, like "Receive rate (Mbps)", in every
// language, so a bare number under a key without one is the channel.
final _int = RegExp(r'^\d{1,3}$');
final _percent = RegExp(r'^(\d{1,3})\s*%$');
final _band = RegExp(r'^(2\.4|5|6)\s*GHz$', caseSensitive: false);

/// Windows reports signal quality in percent; this maps it to the usual
/// dBm scale (100% ≈ -50 dBm, 0% ≈ -100 dBm).
int signalPercentToDbm(int percent) =>
    (percent.clamp(0, 100) / 2 - 100).round();

/// The center frequency of a Wi-Fi [channel], using [band] when Windows
/// names it (6 GHz channels reuse the 5 GHz numbers).
int? channelFrequency(int channel, String? band) {
  if (band == '6') return 5950 + 5 * channel;
  if (channel == 14) return 2484;
  if (channel >= 1 && channel <= 13) return 2407 + 5 * channel;
  if (channel >= 32 && channel <= 177) return 5000 + 5 * channel;
  return null;
}

/// Reads every access point from `netsh wlan show networks mode=bssid`.
///
/// Labels are translated on non-English Windows, so the parser leans on the
/// values instead: a MAC address starts each access point, its signal is the
/// percent value, and its channel is the first plain number after the MAC.
List<WindowsAccessPoint> parseNetshNetworks(String text) {
  final points = <WindowsAccessPoint>[];
  String? ssid;
  String? bssid;
  int? signal;
  int? channel;
  String? band;

  void flush() {
    if (bssid != null) {
      points.add(
        WindowsAccessPoint(
          ssid: ssid == null || ssid.isEmpty ? null : ssid,
          bssid: bssid!.toLowerCase().replaceAll('-', ':'),
          rssi: signal == null ? null : signalPercentToDbm(signal!),
          frequency: channel == null ? null : channelFrequency(channel!, band),
        ),
      );
    }
    bssid = null;
    signal = null;
    channel = null;
    band = null;
  }

  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final match = _line.firstMatch(raw);
    if (match == null) continue;
    final key = match.group(1)!.trim();
    final value = match.group(2)!.trim();
    if (RegExp(r'^SSID(\s+\d+)?$').hasMatch(key)) {
      flush();
      ssid = value;
    } else if (_mac.hasMatch(value) && key.toUpperCase().contains('BSSID')) {
      flush();
      bssid = value;
    } else if (bssid != null) {
      final percent = _percent.firstMatch(value);
      if (percent != null && signal == null) {
        signal = int.parse(percent.group(1)!);
      } else if (_band.hasMatch(value)) {
        band = _band.firstMatch(value)!.group(1);
      } else if (_int.hasMatch(value) &&
          channel == null &&
          !key.contains('(')) {
        channel = int.parse(value);
      }
    }
  }
  flush();
  return points;
}

/// Reads the first connected interface from `netsh wlan show interfaces`.
WindowsWifiLink? parseNetshInterfaces(String text) {
  String? ssid;
  String? bssid;
  int? channel;
  int? signal;
  String? band;
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final match = _line.firstMatch(raw);
    if (match == null) continue;
    final key = match.group(1)!.trim();
    final value = match.group(2)!.trim();
    if (key == 'SSID' && ssid == null) {
      ssid = value;
    } else if (_mac.hasMatch(value) && key.toUpperCase().contains('BSSID')) {
      bssid ??= value.toLowerCase().replaceAll('-', ':');
    } else if (bssid != null) {
      final percent = _percent.firstMatch(value);
      if (percent != null && signal == null) {
        signal = int.parse(percent.group(1)!);
      } else if (_band.hasMatch(value)) {
        band ??= _band.firstMatch(value)!.group(1);
      } else if (_int.hasMatch(value) &&
          channel == null &&
          !key.contains('(')) {
        channel = int.parse(value);
      }
    }
  }
  if (bssid == null) return null;
  return WindowsWifiLink(
    ssid: ssid == null || ssid.isEmpty ? null : ssid,
    bssid: bssid,
    frequency: channel == null ? null : channelFrequency(channel, band),
    rssi: signal == null ? null : signalPercentToDbm(signal),
  );
}
