import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

enum VpnObservation {
  unknown('VPN state unavailable'),
  noAndroidVpn('VPN not detected on the active network'),
  androidVpn('Android VPN active'),
  tailscaleNoExit('Tailscale connected · no exit node'),
  tailscaleExit('Tailscale exit node online'),
  tailscaleExitOffline('Selected Tailscale exit node unavailable'),
  tailscaleStopped('Tailscale disconnected');

  const VpnObservation(this.label);
  final String label;

  bool? get comparisonSide => switch (this) {
    noAndroidVpn || tailscaleNoExit || tailscaleStopped => false,
    androidVpn || tailscaleExit => true,
    unknown || tailscaleExitOffline => null,
  };
}

const _vpnChannel = MethodChannel('com.ruhulaminrevens.netcare_pro/network');

Future<VpnObservation> readVpnObservation() async {
  try {
    if (Platform.isAndroid) {
      final active = await _vpnChannel.invokeMethod<bool>('isVpnActive');
      return switch (active) {
        true => VpnObservation.androidVpn,
        false => VpnObservation.noAndroidVpn,
        null => VpnObservation.unknown,
      };
    }
    if (Platform.isWindows) return await _readTailscale();
  } on Exception {
    return VpnObservation.unknown;
  }
  return VpnObservation.unknown;
}

VpnObservation parseTailscaleObservation(String output) {
  final Object? status;
  try {
    status = jsonDecode(output);
  } on FormatException {
    return VpnObservation.unknown;
  }
  if (status is! Map<String, dynamic>) return VpnObservation.unknown;
  final backend = status['BackendState'];
  if (backend == 'Stopped') return VpnObservation.tailscaleStopped;
  if (backend != 'Running') return VpnObservation.unknown;
  final exit = status['ExitNodeStatus'];
  if (exit == null) return VpnObservation.tailscaleNoExit;
  if (exit is! Map<String, dynamic>) return VpnObservation.unknown;
  return switch (exit['Online']) {
    true => VpnObservation.tailscaleExit,
    false => VpnObservation.tailscaleExitOffline,
    _ => VpnObservation.unknown,
  };
}

Future<VpnObservation> _readTailscale() async {
  final folder = Platform.environment['ProgramFiles'];
  if (folder == null) return VpnObservation.unknown;
  final executable = File('$folder\\Tailscale\\tailscale.exe');
  if (!await executable.exists()) return VpnObservation.unknown;

  final process = await Process.start(executable.path, ['status', '--json']);
  final result = Future.wait<Object>([
    process.stdout.transform(utf8.decoder).join(),
    process.stderr.drain<void>().then<Object>((_) => ''),
    process.exitCode,
  ]);
  try {
    final values = await result.timeout(const Duration(seconds: 2));
    if (values[2] != 0) return VpnObservation.unknown;
    return parseTailscaleObservation(values.first as String);
  } finally {
    process.kill();
  }
}
