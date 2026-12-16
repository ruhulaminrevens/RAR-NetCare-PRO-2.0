import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'device_info_service.dart' show ProcessRunner;

/// How the Wi-Fi the device is on protects what it sends over the air.
enum WifiSecurity {
  /// No password: anyone nearby can read unencrypted traffic.
  open,

  /// Enhanced Open: no password, but each device gets its own encryption.
  owe,

  /// WEP: broken encryption, about as weak as open.
  wep,

  /// WPA (TKIP): old and weak.
  wpa,
  wpa2,
  wpa3,

  /// Work or campus login (802.1X).
  enterprise,
  unknown;

  /// Open and WEP networks let anyone nearby read unencrypted traffic.
  bool get exposed => this == open || this == wep;

  static WifiSecurity parse(String? value) {
    final text = value?.trim().toLowerCase() ?? '';
    if (text.isEmpty) return unknown;
    for (final kind in values) {
      if (kind.name == text) return kind;
    }
    if (text.contains('enterprise') || text.contains('802.1x')) {
      return enterprise;
    }
    if (text.contains('wpa3') || text.contains('sae')) return wpa3;
    if (text.contains('owe') || text.contains('enhanced open')) return owe;
    if (text.contains('wpa2') || text.contains('rsn')) return wpa2;
    if (text.contains('wpa')) return wpa;
    if (text.contains('wep')) return wep;
    if (text == 'open' || text == '--' || text == 'none') return open;
    return unknown;
  }
}

/// The result of one network check.
enum CheckState { ok, problem, unknown }

/// What the page says overall.
enum SafetyVerdict {
  safe,
  caution,
  risk,

  /// The device is not on Wi-Fi, so the Wi-Fi checks do not apply.
  notWifi,

  /// No internet, so nothing could be checked.
  offline,
}

/// What [WifiSafetyService] found about the current connection.
class WifiSafetyReport {
  const WifiSafetyReport({
    this.connection = 'unknown',
    this.ssid,
    this.security = WifiSecurity.unknown,
    this.vpn,
    this.warp,
    this.privateDns,
    this.privateDnsServer,
    this.captive = CheckState.unknown,
    this.dns = CheckState.unknown,
    this.tls = CheckState.unknown,
  });

  /// wifi, mobileData, ethernet, noConnection, otherConnection or unknown.
  final String connection;
  final String? ssid;
  final WifiSecurity security;

  /// A VPN app is running (null when the platform cannot tell).
  final bool? vpn;

  /// Cloudflare reports this connection as going through WARP.
  final bool? warp;

  /// Android's Private DNS (DNS over TLS) is in use.
  final bool? privateDns;
  final String? privateDnsServer;

  /// Problem: a login page sits in front of the internet.
  final CheckState captive;

  /// Problem: names that do not exist still get an answer, so the network
  /// rewrites DNS.
  final CheckState dns;

  /// Problem: a secure site's certificate did not check out, so something on
  /// the path may be reading encrypted traffic.
  final CheckState tls;

  bool get onWifi => connection == 'wifi';

  /// Traffic is wrapped by a VPN or WARP before it reaches this network.
  bool get protected => vpn == true || warp == true;

  bool get offline =>
      connection == 'noConnection' ||
      (captive == CheckState.unknown &&
          dns == CheckState.unknown &&
          tls == CheckState.unknown &&
          !onWifi);

  SafetyVerdict get verdict {
    if (offline) return SafetyVerdict.offline;
    if (!onWifi) return SafetyVerdict.notWifi;
    final portal = captive == CheckState.problem;
    if (tls == CheckState.problem && !portal) return SafetyVerdict.risk;
    if (security.exposed && !protected) return SafetyVerdict.risk;
    if (dns == CheckState.problem && !protected && privateDns != true) {
      return SafetyVerdict.risk;
    }
    if (portal ||
        security == WifiSecurity.wpa ||
        dns == CheckState.problem ||
        (security == WifiSecurity.unknown && !protected)) {
      return SafetyVerdict.caution;
    }
    return SafetyVerdict.safe;
  }

  WifiSafetyReport copyWith({
    CheckState? captive,
    CheckState? dns,
    CheckState? tls,
    bool? warp,
  }) => WifiSafetyReport(
    connection: connection,
    ssid: ssid,
    security: security,
    vpn: vpn,
    warp: warp ?? this.warp,
    privateDns: privateDns,
    privateDnsServer: privateDnsServer,
    captive: captive ?? this.captive,
    dns: dns ?? this.dns,
    tls: tls ?? this.tls,
  );
}

/// What a check of Cloudflare's trace page found.
class TraceResult {
  const TraceResult(this.tls, {this.warp});

  final CheckState tls;
  final bool? warp;
}

/// The network checks, split out so tests can answer them.
abstract class SafetyProbes {
  /// A known page that answers 204 with an empty body. Anything else means a
  /// login page or a filter is in the way.
  Future<CheckState> captivePortal();

  /// Looks up a made-up name that cannot exist. An answer means the network
  /// rewrites DNS.
  Future<CheckState> dnsRewrite();

  /// Opens Cloudflare's public trace page over HTTPS: a certificate error
  /// means something may be reading encrypted traffic, and the page says
  /// whether the connection goes through WARP.
  Future<TraceResult> trace();
}

class LiveSafetyProbes implements SafetyProbes {
  const LiveSafetyProbes();

  static const _timeout = Duration(seconds: 6);

  @override
  Future<CheckState> captivePortal() async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client
          .getUrl(
            Uri.parse('http://connectivitycheck.gstatic.com/generate_204'),
          )
          .timeout(_timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      final body = await response.fold<int>(0, (n, chunk) => n + chunk.length);
      return response.statusCode == 204 && body == 0
          ? CheckState.ok
          : CheckState.problem;
    } catch (_) {
      return CheckState.unknown;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<CheckState> dnsRewrite() async {
    try {
      await InternetAddress.lookup('one.one.one.one').timeout(_timeout);
    } catch (_) {
      return CheckState.unknown;
    }
    final name =
        'nc-${Random().nextInt(1 << 32).toRadixString(36)}.example.com';
    try {
      final found = await InternetAddress.lookup(name).timeout(_timeout);
      return found.isEmpty ? CheckState.ok : CheckState.problem;
    } on SocketException {
      return CheckState.ok;
    } catch (_) {
      return CheckState.unknown;
    }
  }

  @override
  Future<TraceResult> trace() async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client
          .getUrl(Uri.parse('https://one.one.one.one/cdn-cgi/trace'))
          .timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      final text = await response
          .transform(const SystemEncoding().decoder)
          .join()
          .timeout(_timeout);
      return TraceResult(CheckState.ok, warp: parseWarp(text));
    } on HandshakeException {
      return const TraceResult(CheckState.problem);
    } on TlsException {
      return const TraceResult(CheckState.problem);
    } catch (_) {
      return const TraceResult(CheckState.unknown);
    } finally {
      client.close(force: true);
    }
  }
}

/// Reads the `warp=` line of Cloudflare's trace page.
bool? parseWarp(String trace) {
  for (final line in trace.split('\n')) {
    final parts = line.trim().split('=');
    if (parts.length == 2 && parts.first == 'warp') {
      return switch (parts.last) {
        'on' || 'plus' => true,
        'off' => false,
        _ => null,
      };
    }
  }
  return null;
}

/// Adapters that look like a VPN tunnel on Windows and Linux.
final _vpnPattern = RegExp(
  r'vpn|wireguard|wintun|tap-|\btun|\bwg\d|warp|openvpn|tailscale|zerotier|'
  r'anyconnect|globalprotect|fortinet|nordlynx|proton|ipsec|ppp',
  caseSensitive: false,
);

bool looksLikeVpn(String adapter) => _vpnPattern.hasMatch(adapter);

/// Reads the `Name : value` lines of `netsh wlan show interfaces`.
Map<String, String> parseNetshInterface(String text) {
  final out = <String, String>{};
  for (final line in text.split('\n')) {
    final index = line.indexOf(':');
    if (index <= 0) continue;
    final key = line.substring(0, index).trim();
    final value = line.substring(index + 1).trim();
    if (key.isEmpty || out.containsKey(key)) continue;
    out[key] = value;
  }
  return out;
}

/// Reads the active line of `nmcli -t -f ACTIVE,SSID,SECURITY dev wifi`.
({String? ssid, WifiSecurity security})? parseNmcli(String text) {
  for (final line in text.split('\n')) {
    if (!line.startsWith('yes:')) continue;
    final fields = line
        .substring(4)
        .replaceAll(r'\:', '\u0000')
        .split(':')
        .map((field) => field.replaceAll('\u0000', ':'))
        .toList();
    final ssid = fields.isEmpty || fields.first.isEmpty ? null : fields.first;
    final flags = fields.length > 1 ? fields.last.trim() : '';
    return (
      ssid: ssid,
      security: flags.isEmpty || flags == '--'
          ? WifiSecurity.open
          : WifiSecurity.parse(flags),
    );
  }
  return null;
}

/// Checks how safe the current connection is: the Wi-Fi's security, a login
/// page, DNS rewriting, certificate trouble and whether a VPN, WARP or
/// encrypted DNS is on. Nothing is sent anywhere but the three public test
/// pages in [LiveSafetyProbes].
class WifiSafetyService {
  WifiSafetyService({
    MethodChannel? channel,
    ProcessRunner? run,
    SafetyProbes? probes,
    String? platform,
  }) : _channel = channel ?? const MethodChannel('netcare/android_diagnostics'),
       _run = run ?? ((exe, args) => Process.run(exe, args)),
       _probes = probes ?? const LiveSafetyProbes(),
       _platform = platform ?? Platform.operatingSystem;

  final MethodChannel _channel;
  final ProcessRunner _run;
  final SafetyProbes _probes;
  final String _platform;

  Future<WifiSafetyReport> check() async {
    final local = await _local();
    final results = await Future.wait<Object>([
      _probes.captivePortal(),
      _probes.dnsRewrite(),
      _probes.trace(),
    ]);
    final trace = results[2] as TraceResult;
    return local.copyWith(
      captive: results[0] as CheckState,
      dns: results[1] as CheckState,
      tls: trace.tls,
      warp: trace.warp,
    );
  }

  Future<WifiSafetyReport> _local() async {
    try {
      return switch (_platform) {
        'android' => await _android(),
        'windows' => await _windows(),
        'linux' => await _linux(),
        _ => const WifiSafetyReport(),
      };
    } catch (_) {
      return const WifiSafetyReport();
    }
  }

  Future<WifiSafetyReport> _android() async {
    final map = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'wifiSafety',
    );
    if (map == null) return const WifiSafetyReport();
    return WifiSafetyReport(
      connection: map['connection'] as String? ?? 'unknown',
      ssid: map['ssid'] as String?,
      security: map['wifiConnected'] == true
          ? WifiSecurity.parse(map['security'] as String?)
          : WifiSecurity.unknown,
      vpn: map['vpn'] as bool?,
      privateDns: map['privateDns'] as bool?,
      privateDnsServer: map['privateDnsServer'] as String?,
    );
  }

  Future<String> _out(String exe, List<String> args) async {
    try {
      final result = await _run(exe, args);
      return result.stdout.toString();
    } catch (_) {
      return '';
    }
  }

  Future<WifiSafetyReport> _windows() async {
    final values = parseNetshInterface(
      await _out('netsh', ['wlan', 'show', 'interfaces']),
    );
    final connected = (values['State'] ?? '').toLowerCase() == 'connected';
    final adapters = await _out('powershell', [
      '-NoProfile',
      '-Command',
      "Get-NetAdapter | Where-Object Status -eq 'Up' | "
          r"ForEach-Object { $_.Name + ' | ' + $_.InterfaceDescription }",
    ]);
    final vpn = adapters
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .any(looksLikeVpn);
    return WifiSafetyReport(
      connection: connected ? 'wifi' : 'otherConnection',
      ssid: connected ? values['SSID'] : null,
      security: connected
          ? WifiSecurity.parse(values['Authentication'])
          : WifiSecurity.unknown,
      vpn: adapters.trim().isEmpty ? null : vpn,
    );
  }

  Future<WifiSafetyReport> _linux() async {
    final wifi = parseNmcli(
      await _out('nmcli', ['-t', '-f', 'ACTIVE,SSID,SECURITY', 'dev', 'wifi']),
    );
    final links = await _out('ip', ['-o', 'link', 'show', 'up']);
    final names = [
      for (final line in links.split('\n'))
        if (line.split(':').length > 1) line.split(':')[1].trim(),
    ];
    return WifiSafetyReport(
      connection: wifi == null ? 'otherConnection' : 'wifi',
      ssid: wifi?.ssid,
      security: wifi?.security ?? WifiSecurity.unknown,
      vpn: names.isEmpty ? null : names.any(looksLikeVpn),
    );
  }
}
