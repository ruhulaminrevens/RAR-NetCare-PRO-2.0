import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';

import '../measurement.dart';
import '../models/network_profile.dart';

enum CheckTarget {
  gateway('Gateway', 'TCP 443/80'),
  dns('System DNS', 'DNS lookup · example.com'),
  endpoint('NetCare', 'HTTPS · /probe'),
  cloudflare('Cloudflare', 'HTTPS · cloudflare.com', 'cloudflare.com'),
  google('Google', 'HTTPS · google.com', 'www.google.com'),
  youtube('YouTube', 'HTTPS · youtube.com', 'www.youtube.com'),
  facebook('Facebook', 'HTTPS · facebook.com', 'www.facebook.com'),
  tiktok('TikTok', 'HTTPS · tiktok.com', 'www.tiktok.com'),
  imo('imo', 'HTTPS · imo.im', 'imo.im'),
  googleDns('Google DNS', 'DNS over HTTPS · dns.google', 'dns.google');

  const CheckTarget(this.label, this.method, [this.host]);
  final String label;
  final String method;
  final String? host;

  /// Fast anycast references next to the sites people use most, so a slow
  /// route can be told apart from a slow line.
  static const defaults = {
    gateway,
    dns,
    endpoint,
    cloudflare,
    googleDns,
    google,
    youtube,
  };
}

class CheckSample {
  const CheckSample({
    required this.time,
    required this.route,
    required this.latency,
    this.wifiRssi,
    this.linkMbps,
    this.availableRamMb,
    this.lowMemory,
    this.freeStorageMb,
  });

  final DateTime time;
  final String route;
  // A present null describes a failed probe. Missing keys were not attempted.
  final Map<CheckTarget, double?> latency;
  final int? wifiRssi;
  final int? linkMbps;
  final int? availableRamMb;
  final bool? lowMemory;
  final int? freeStorageMb;

  Map<String, Object?> toJson() => {
    'time': time.toUtc().toIso8601String(),
    'route': route,
    'latency': latency.map((target, value) => MapEntry(target.name, value)),
    'wifiRssi': wifiRssi,
    'linkMbps': linkMbps,
    'availableRamMb': availableRamMb,
    'lowMemory': lowMemory,
    'freeStorageMb': freeStorageMb,
  };

  factory CheckSample.fromJson(Map<String, Object?> json) {
    final values = Map<String, Object?>.from(json['latency'] as Map);
    return CheckSample(
      time: DateTime.parse(json['time'] as String),
      route: json['route'] as String,
      latency: {
        for (final target in CheckTarget.values)
          if (values.containsKey(target.name))
            target: (values[target.name] as num?)?.toDouble(),
      },
      wifiRssi: json['wifiRssi'] as int?,
      linkMbps: json['linkMbps'] as int?,
      availableRamMb: json['availableRamMb'] as int?,
      lowMemory: json['lowMemory'] as bool?,
      freeStorageMb: json['freeStorageMb'] as int?,
    );
  }
}

class NetworkCheckReport {
  const NetworkCheckReport({
    required this.startedAt,
    required this.elapsed,
    required this.samples,
  });

  final DateTime startedAt;
  final Duration elapsed;
  final List<CheckSample> samples;

  Set<String> get routes => samples.map((sample) => sample.route).toSet();

  Map<String, Object?> toJson() => {
    'startedAt': startedAt.toUtc().toIso8601String(),
    'elapsedMs': elapsed.inMilliseconds,
    'samples': samples.map((sample) => sample.toJson()).toList(),
  };

  factory NetworkCheckReport.fromJson(Map<String, Object?> json) =>
      NetworkCheckReport(
        startedAt: DateTime.parse(json['startedAt'] as String),
        elapsed: Duration(milliseconds: json['elapsedMs'] as int),
        samples: [
          for (final sample in json['samples'] as List)
            CheckSample.fromJson(Map<String, Object?>.from(sample as Map)),
        ],
      );
}

class NetworkCheckService {
  static const _channel = MethodChannel('netcare/android_diagnostics');
  static const _timeout = Duration(seconds: 3);
  final _clients = <HttpClient>{};
  int _generation = 0;

  void cancel() {
    _generation++;
    for (final client in _clients) {
      client.close(force: true);
    }
    _clients.clear();
  }

  Future<CheckSample?> sample({
    required Set<CheckTarget> targets,
    required NetworkSnapshot? snapshot,
  }) async {
    final generation = _generation;
    final begin = await _connection(snapshot);
    if (generation != _generation) return null;
    final checked = <CheckTarget, double?>{};
    if (begin.route != 'noConnection') {
      final values = await Future.wait(
        targets
            .where(
              (target) =>
                  target != CheckTarget.gateway || begin.gateway != null,
            )
            .map((target) async {
              final value = switch (target) {
                CheckTarget.gateway => await _gateway(begin.gateway!),
                CheckTarget.dns => await _dns(),
                _ => await _https(target),
              };
              return MapEntry(target, value);
            }),
      );
      checked.addEntries(values);
    }
    if (generation != _generation) return null;
    final end = await _connection(snapshot);
    if (generation != _generation) return null;
    // Keep radio observations, but discard timings from a round that changed route.
    final sameRoute = begin.route == end.route && begin.handle == end.handle;
    return CheckSample(
      time: DateTime.now(),
      route: sameRoute ? begin.route : 'routeChanged',
      latency: sameRoute ? checked : const {},
      wifiRssi: end.wifiRssi,
      linkMbps: end.linkMbps,
      availableRamMb: end.availableRamMb,
      lowMemory: end.lowMemory,
      freeStorageMb: end.freeStorageMb,
    );
  }

  Future<_Connection> _connection(NetworkSnapshot? snapshot) async {
    if (Platform.isAndroid) {
      try {
        final m = await _channel
            .invokeMapMethod<String, Object?>('monitorSample')
            .timeout(_timeout);
        if (m != null) {
          return _Connection(
            route: m['route'] as String? ?? 'noConnection',
            handle: m['handle'] as int?,
            gateway: InternetAddress.tryParse(m['gateway'] as String? ?? ''),
            wifiRssi: m['wifiRssi'] as int?,
            linkMbps: m['linkMbps'] as int?,
            availableRamMb: (m['availableRamMb'] as num?)?.toInt(),
            lowMemory: m['lowMemory'] as bool?,
            freeStorageMb: (m['freeStorageMb'] as num?)?.toInt(),
          );
        }
      } on Exception {
        // Fall back to the transport API if the native bridge is unavailable.
      }
    }
    try {
      final transports = await Connectivity().checkConnectivity().timeout(
        _timeout,
      );
      final route = switch (transports.length == 1 ? transports.single : null) {
        ConnectivityResult.none => 'noConnection',
        ConnectivityResult.wifi => 'wifi',
        ConnectivityResult.ethernet => 'ethernet',
        ConnectivityResult.mobile => 'mobileData',
        _ => transports.contains(ConnectivityResult.vpn) ? 'vpn' : 'unknown',
      };
      return _Connection(
        route: route,
        gateway: route == 'wifi' || route == 'ethernet'
            ? InternetAddress.tryParse(snapshot?.gateway ?? '')
            : null,
      );
    } on Exception {
      return const _Connection(route: 'unknown');
    }
  }

  Future<double?> _gateway(InternetAddress gateway) async {
    for (final port in [443, 80]) {
      final watch = Stopwatch()..start();
      try {
        final socket = await Socket.connect(gateway, port, timeout: _timeout);
        socket.destroy();
        return watch.elapsedMicroseconds / 1000;
      } on Exception {
        // Try the alternate web-management port without sending application data.
      }
    }
    return null;
  }

  Future<double?> _dns() async {
    final watch = Stopwatch()..start();
    try {
      final addresses = await InternetAddress.lookup('example.com')
          .timeout(_timeout);
      return addresses.isEmpty ? null : watch.elapsedMicroseconds / 1000;
    } on Exception {
      return null;
    }
  }

  Future<double?> _https(CheckTarget target) async {
    final uri = switch (target) {
      CheckTarget.endpoint => Target.startup().origin?.resolve('/probe'),
      CheckTarget.googleDns => Uri.https('dns.google', '/resolve', {
        'name': 'example.com',
        'type': 'A',
      }),
      _ => Uri.https(target.host!, '/'),
    };
    if (uri == null) return null;
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..findProxy = (_) => 'DIRECT';
    _clients.add(client);
    final watch = Stopwatch()..start();
    try {
      final request = await client
          .openUrl(
            target == CheckTarget.endpoint || target == CheckTarget.googleDns
                ? 'GET'
                : 'HEAD',
            uri,
          )
          .timeout(_timeout);
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      final status = response.statusCode;
      if (target == CheckTarget.endpoint && status != 204) return null;
      if (target == CheckTarget.googleDns && status != 200) return null;
      return watch.elapsedMicroseconds / 1000;
    } on Exception {
      return null;
    } finally {
      _clients.remove(client);
      client.close(force: true);
    }
  }
}

class _Connection {
  const _Connection({
    required this.route,
    this.handle,
    this.gateway,
    this.wifiRssi,
    this.linkMbps,
    this.availableRamMb,
    this.lowMemory,
    this.freeStorageMb,
  });

  final String route;
  final int? handle;
  final InternetAddress? gateway;
  final int? wifiRssi;
  final int? linkMbps;
  final int? availableRamMb;
  final bool? lowMemory;
  final int? freeStorageMb;
}
