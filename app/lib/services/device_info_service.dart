import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// What NetCare PRO can read about the device it runs on. Every field is
/// optional: each platform reports what it can, and nothing leaves the device.
class DeviceInfo {
  const DeviceInfo({
    this.name,
    this.manufacturer,
    this.model,
    this.osName,
    this.osVersion,
    this.osBuild,
    this.securityPatch,
    this.kernel,
    this.architecture,
    this.cpu,
    this.cores,
    this.threads,
    this.maxClockMhz,
    this.l2CacheKb,
    this.l3CacheKb,
    this.gpu,
    this.ramTotalBytes,
    this.ramFreeBytes,
    this.storageTotalBytes,
    this.storageFreeBytes,
    this.processes,
    this.uptime,
    this.wifiStandard,
    this.wifiSupported,
    this.wifiAdapter,
    this.batteryPercent,
    this.charging,
    this.screen,
  });

  final String? name;
  final String? manufacturer;
  final String? model;
  final String? osName;
  final String? osVersion;
  final String? osBuild;
  final String? securityPatch;
  final String? kernel;
  final String? architecture;
  final String? cpu;
  final int? cores;
  final int? threads;
  final int? maxClockMhz;
  final int? l2CacheKb;
  final int? l3CacheKb;
  final String? gpu;
  final int? ramTotalBytes;
  final int? ramFreeBytes;
  final int? storageTotalBytes;
  final int? storageFreeBytes;
  final int? processes;
  final Duration? uptime;

  /// The 802.11 standard of the current Wi-Fi link, such as `802.11ax`.
  final String? wifiStandard;

  /// Every standard or band the Wi-Fi adapter supports, as reported.
  final String? wifiSupported;
  final String? wifiAdapter;
  final int? batteryPercent;
  final bool? charging;
  final String? screen;

  double? get ramUsedShare => _share(ramTotalBytes, ramFreeBytes);
  double? get storageUsedShare => _share(storageTotalBytes, storageFreeBytes);

  static double? _share(int? total, int? free) {
    if (total == null || free == null || total <= 0) return null;
    return ((total - free) / total).clamp(0.0, 1.0);
  }

  static DeviceInfo fromMap(Map<dynamic, dynamic> map) {
    String? text(String key) {
      final value = map[key]?.toString().trim();
      return value == null || value.isEmpty || value == 'null' ? null : value;
    }

    int? whole(String key) {
      final value = map[key];
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString().trim() ?? '');
    }

    final uptimeSeconds = whole('uptimeSeconds');
    final charging = map['charging'];
    return DeviceInfo(
      name: text('name'),
      manufacturer: text('manufacturer'),
      model: text('model'),
      osName: text('osName'),
      osVersion: text('osVersion'),
      osBuild: text('osBuild'),
      securityPatch: text('securityPatch'),
      kernel: text('kernel'),
      architecture: text('architecture'),
      cpu: text('cpu'),
      cores: whole('cores'),
      threads: whole('threads'),
      maxClockMhz: whole('maxClockMhz'),
      l2CacheKb: whole('l2CacheKb'),
      l3CacheKb: whole('l3CacheKb'),
      gpu: text('gpu'),
      ramTotalBytes: whole('ramTotalBytes'),
      ramFreeBytes: whole('ramFreeBytes'),
      storageTotalBytes: whole('storageTotalBytes'),
      storageFreeBytes: whole('storageFreeBytes'),
      processes: whole('processes'),
      uptime: uptimeSeconds == null ? null : Duration(seconds: uptimeSeconds),
      wifiStandard: text('wifiStandard'),
      wifiSupported: text('wifiSupported'),
      wifiAdapter: text('wifiAdapter'),
      batteryPercent: whole('batteryPercent'),
      charging: charging is bool ? charging : null,
      screen: text('screen'),
    );
  }
}

/// Wi-Fi generation names for 802.11 standards, for example `Wi-Fi 6`.
String? wifiGeneration(String? standard) {
  final s = standard?.toLowerCase().replaceAll(' ', '') ?? '';
  if (s.contains('802.11be')) return 'Wi-Fi 7';
  if (s.contains('802.11ax')) return 'Wi-Fi 6';
  if (s.contains('802.11ac')) return 'Wi-Fi 5';
  if (s.contains('802.11n')) return 'Wi-Fi 4';
  if (s.contains('802.11g')) return 'Wi-Fi 3';
  if (s.contains('802.11a')) return 'Wi-Fi 2';
  if (s.contains('802.11b')) return 'Wi-Fi 1';
  return null;
}

/// A size in bytes as GB or MB with one decimal, such as `7.8 GB`.
String formatBytes(int? bytes) {
  if (bytes == null || bytes < 0) return '—';
  const gb = 1024 * 1024 * 1024;
  const mb = 1024 * 1024;
  if (bytes >= 1024 * gb) {
    return '${(bytes / (1024 * gb)).toStringAsFixed(1)} TB';
  }
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
  return '${(bytes / mb).toStringAsFixed(0)} MB';
}

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> args,
);
typedef FileReader = Future<String?> Function(String path);

/// Reads [DeviceInfo] on Android (through the app's own channel), Windows
/// (PowerShell and netsh) and Linux (/proc and /sys). Other platforms get
/// what Dart itself can tell.
class DeviceInfoService {
  DeviceInfoService({
    MethodChannel? channel,
    ProcessRunner? run,
    FileReader? read,
    String? platform,
  }) : _channel = channel ?? const MethodChannel('netcare/android_diagnostics'),
       _run = run ?? ((exe, args) => Process.run(exe, args)),
       _read = read ?? _readFile,
       _platform = platform ?? Platform.operatingSystem;

  final MethodChannel _channel;
  final ProcessRunner _run;
  final FileReader _read;
  final String _platform;

  static Future<String?> _readFile(String path) async {
    try {
      return await File(path).readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<DeviceInfo> load() async {
    try {
      return switch (_platform) {
        'android' => await _android(),
        'windows' => await _windows(),
        'linux' => await _linux(),
        _ => _basic(),
      };
    } catch (_) {
      return _basic();
    }
  }

  DeviceInfo _basic() => DeviceInfo(
    name: _safe(() => Platform.localHostname),
    osName: _platform,
    osVersion: _safe(() => Platform.operatingSystemVersion),
    threads: _safe(() => Platform.numberOfProcessors),
  );

  static T? _safe<T>(T Function() read) {
    try {
      return read();
    } catch (_) {
      return null;
    }
  }

  Future<DeviceInfo> _android() async {
    final map = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'deviceInfo',
    );
    if (map == null) return _basic();
    return DeviceInfo.fromMap(map);
  }

  static const _windowsScript = r'''
$ErrorActionPreference = 'SilentlyContinue'
$cs = Get-CimInstance Win32_ComputerSystem
$os = Get-CimInstance Win32_OperatingSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
$gpu = Get-CimInstance Win32_VideoController | Select-Object -First 1
$cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$bat = Get-CimInstance Win32_Battery | Select-Object -First 1
[pscustomobject]@{
  name = $env:COMPUTERNAME
  manufacturer = $cs.Manufacturer
  model = $cs.Model
  osName = $os.Caption
  osVersion = $cv.DisplayVersion
  osBuild = "$($os.BuildNumber).$($cv.UBR)"
  architecture = $os.OSArchitecture
  cpu = "$($cpu.Name)".Trim()
  cores = $cpu.NumberOfCores
  threads = $cpu.NumberOfLogicalProcessors
  maxClockMhz = $cpu.MaxClockSpeed
  l2CacheKb = $cpu.L2CacheSize
  l3CacheKb = $cpu.L3CacheSize
  gpu = $gpu.Name
  ramTotalBytes = [int64]$cs.TotalPhysicalMemory
  ramFreeBytes = [int64]$os.FreePhysicalMemory * 1024
  storageTotalBytes = [int64]$disk.Size
  storageFreeBytes = [int64]$disk.FreeSpace
  processes = (Get-Process).Count
  uptimeSeconds = [int64]((Get-Date) - $os.LastBootUpTime).TotalSeconds
  batteryPercent = $bat.EstimatedChargeRemaining
  charging = if ($bat) { $bat.BatteryStatus -eq 2 } else { $null }
  screen = "$($gpu.CurrentHorizontalResolution) x $($gpu.CurrentVerticalResolution)"
} | ConvertTo-Json -Compress
''';

  Future<DeviceInfo> _windows() async {
    final result = await _run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      _windowsScript,
    ]);
    final out = result.stdout.toString().trim();
    final map = out.isEmpty ? <String, dynamic>{} : jsonDecode(out) as Map;
    final screen = map['screen']?.toString().trim();
    if (screen == 'x' || screen == ' x ') map['screen'] = null;
    final wifi = await _windowsWifi();
    return DeviceInfo.fromMap({...map, ...wifi});
  }

  Future<Map<String, String>> _windowsWifi() async {
    final out = <String, String>{};
    try {
      final interfaces = await _run('netsh', ['wlan', 'show', 'interfaces']);
      final lines = interfaces.stdout.toString().split('\n');
      out.addAll(
        _netshValues(lines, const {
          'Radio type': 'wifiStandard',
          'Description': 'wifiAdapter',
        }),
      );
      final drivers = await _run('netsh', ['wlan', 'show', 'drivers']);
      out.addAll(
        _netshValues(drivers.stdout.toString().split('\n'), const {
          'Radio types supported': 'wifiSupported',
        }),
      );
    } catch (_) {}
    return out;
  }

  static Map<String, String> _netshValues(
    List<String> lines,
    Map<String, String> keys,
  ) {
    final out = <String, String>{};
    for (final line in lines) {
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      final label = line.substring(0, colon).trim();
      final key = keys[label];
      if (key == null || out.containsKey(key)) continue;
      final value = line.substring(colon + 1).trim();
      if (value.isNotEmpty) out[key] = value;
    }
    return out;
  }

  Future<DeviceInfo> _linux() async {
    final map = <String, dynamic>{'name': _safe(() => Platform.localHostname)};
    final release = await _read('/etc/os-release');
    if (release != null) {
      final values = _keyValues(release.split('\n'), '=');
      map['osName'] = _unquote(values['PRETTY_NAME'] ?? values['NAME']);
    }
    map['kernel'] = (await _read('/proc/sys/kernel/osrelease'))?.trim();
    map['manufacturer'] = (await _read('/sys/class/dmi/id/sys_vendor'))?.trim();
    map['model'] = (await _read('/sys/class/dmi/id/product_name'))?.trim();

    final cpuinfo = await _read('/proc/cpuinfo');
    if (cpuinfo != null) {
      final lines = cpuinfo.split('\n');
      final values = _keyValues(lines, ':');
      map['cpu'] = values['model name'] ?? values['Hardware'];
      map['threads'] = lines.where((l) => l.startsWith('processor')).length;
      map['cores'] = int.tryParse(values['cpu cores'] ?? '');
      final cache = RegExp(r'(\d+)').firstMatch(values['cache size'] ?? '');
      if (cache != null) map['l3CacheKb'] = int.parse(cache.group(1)!);
      final mhz = double.tryParse(values['cpu MHz'] ?? '');
      if (mhz != null) map['maxClockMhz'] = mhz.round();
    }
    final maxFreq = await _read(
      '/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq',
    );
    final khz = int.tryParse(maxFreq?.trim() ?? '');
    if (khz != null) map['maxClockMhz'] = khz ~/ 1000;
    map['architecture'] = (await _run('uname', [
      '-m',
    ])).stdout.toString().trim();

    final meminfo = await _read('/proc/meminfo');
    if (meminfo != null) {
      final values = _keyValues(meminfo.split('\n'), ':');
      int? kb(String key) =>
          int.tryParse((values[key] ?? '').replaceAll(RegExp(r'[^0-9]'), ''));
      final total = kb('MemTotal');
      final free = kb('MemAvailable');
      if (total != null) map['ramTotalBytes'] = total * 1024;
      if (free != null) map['ramFreeBytes'] = free * 1024;
    }

    final df = await _run('df', ['-B1', '/']);
    final row = df.stdout.toString().trim().split('\n').skip(1).firstOrNull;
    final cols = row?.split(RegExp(r'\s+'));
    if (cols != null && cols.length >= 4) {
      map['storageTotalBytes'] = int.tryParse(cols[1]);
      map['storageFreeBytes'] = int.tryParse(cols[3]);
    }

    try {
      map['processes'] = Directory('/proc')
          .listSync()
          .where((e) => RegExp(r'/\d+$').hasMatch(e.path))
          .length;
    } catch (_) {}
    final uptime = await _read('/proc/uptime');
    final seconds = double.tryParse(uptime?.split(' ').first ?? '');
    if (seconds != null) map['uptimeSeconds'] = seconds.round();
    return DeviceInfo.fromMap(map);
  }

  static Map<String, String> _keyValues(List<String> lines, String sep) {
    final out = <String, String>{};
    for (final line in lines) {
      final at = line.indexOf(sep);
      if (at <= 0) continue;
      final key = line.substring(0, at).trim();
      out.putIfAbsent(key, () => line.substring(at + 1).trim());
    }
    return out;
  }

  static String? _unquote(String? value) =>
      value?.replaceAll('"', '').replaceAll("'", '').trim();
}
