import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../services/device_info_service.dart';

/// Home's last card: what this phone or PC is, read on the device only.
class DeviceInfoCard extends StatefulWidget {
  const DeviceInfoCard({required this.strings, this.service, super.key});

  final AppStrings strings;
  final DeviceInfoService? service;

  @override
  State<DeviceInfoCard> createState() => _DeviceInfoCardState();
}

class _DeviceInfoCardState extends State<DeviceInfoCard> {
  late final DeviceInfoService _service = widget.service ?? DeviceInfoService();
  DeviceInfo? _info;
  bool _loading = true;

  String t(String key) => widget.strings.t(key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final info = await _service.load();
    if (!mounted) return;
    setState(() {
      _info = info;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return NcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcCardHeader(
            title: t('deviceInfoTitle'),
            subtitle: t('deviceInfoSubtitle'),
            icon: Icons.devices_rounded,
            trailing: IconButton(
              key: const ValueKey('deviceInfoRefresh'),
              tooltip: t('refresh'),
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          const SizedBox(height: NcSpace.lg),
          if (info == null)
            NcEmptyState(
              loading: _loading,
              icon: Icons.devices_rounded,
              message: t('deviceInfoLoading'),
            )
          else
            ..._body(context, info),
        ],
      ),
    );
  }

  List<Widget> _body(BuildContext context, DeviceInfo info) {
    String? join(List<String?> parts, [String sep = ' ']) {
      final kept = parts.whereType<String>().where((p) => p.isNotEmpty);
      return kept.isEmpty ? null : kept.join(sep);
    }

    final model = join([
      if (info.model == null ||
          !info.model!.toLowerCase().startsWith(
            (info.manufacturer ?? '').toLowerCase(),
          ))
        info.manufacturer,
      info.model,
    ]);
    final cache = join([
      if (info.l2CacheKb != null && info.l2CacheKb! > 0)
        'L2 ${_cache(info.l2CacheKb!)}',
      if (info.l3CacheKb != null && info.l3CacheKb! > 0)
        'L3 ${_cache(info.l3CacheKb!)}',
    ], ' · ');
    final cores = join([
      if (info.cores != null) '${info.cores} ${t('deviceCores')}',
      if (info.threads != null) '${info.threads} ${t('deviceThreads')}',
    ], ' · ');
    final generation = wifiGeneration(info.wifiStandard);
    final wifi = info.wifiStandard == null
        ? null
        : generation == null
        ? info.wifiStandard
        : '$generation (${info.wifiStandard})';
    final topGeneration = wifiGeneration(info.wifiSupported);
    final supported = topGeneration == null
        ? info.wifiSupported
        : t('deviceUpTo').replaceAll('{g}', topGeneration);
    final battery = info.batteryPercent == null
        ? null
        : '${info.batteryPercent}%${info.charging == true ? ' · ${t('deviceCharging')}' : ''}';

    final groups = <(String, IconData, List<(String, String?)>)>[
      (
        t('deviceGroupDevice'),
        Icons.smartphone_rounded,
        [
          (t('deviceName'), info.name),
          (t('deviceModel'), model),
          (t('deviceOs'), join([info.osName, info.osVersion], ' · ')),
          (t('deviceBuild'), info.osBuild),
          (t('deviceSecurityPatch'), info.securityPatch),
          (
            t('deviceUptime'),
            info.uptime == null ? null : _uptime(info.uptime!),
          ),
          (t('deviceBattery'), battery),
          (t('deviceScreen'), info.screen),
        ],
      ),
      (
        t('deviceGroupProcessor'),
        Icons.memory_rounded,
        [
          (t('deviceCpu'), info.cpu),
          (t('deviceCoresLabel'), cores),
          (
            t('deviceClock'),
            info.maxClockMhz == null || info.maxClockMhz! <= 0
                ? null
                : '${(info.maxClockMhz! / 1000).toStringAsFixed(2)} GHz',
          ),
          (t('deviceCache'), cache),
          (t('deviceArch'), info.architecture),
          (t('deviceKernel'), info.kernel),
          (
            t('deviceProcesses'),
            info.processes == null ? null : '${info.processes}',
          ),
          (t('deviceGpu'), info.gpu),
        ],
      ),
      (
        t('deviceGroupWifi'),
        Icons.wifi_rounded,
        [
          (t('deviceWifiNow'), wifi ?? t('deviceWifiNotConnected')),
          (t('deviceWifiSupported'), supported),
          (t('deviceWifiAdapter'), info.wifiAdapter),
        ],
      ),
    ];

    return [
      LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final ram = _UsageBar(
            key: const ValueKey('deviceRam'),
            icon: Icons.memory_rounded,
            label: t('deviceRam'),
            share: info.ramUsedShare,
            detail: _usage(info.ramTotalBytes, info.ramFreeBytes),
          );
          final storage = _UsageBar(
            key: const ValueKey('deviceStorage'),
            icon: Icons.storage_rounded,
            label: t('deviceStorage'),
            share: info.storageUsedShare,
            detail: _usage(info.storageTotalBytes, info.storageFreeBytes),
          );
          return wide
              ? Row(
                  children: [
                    Expanded(child: ram),
                    const SizedBox(width: NcSpace.md),
                    Expanded(child: storage),
                  ],
                )
              : Column(
                  children: [
                    ram,
                    const SizedBox(height: NcSpace.md),
                    storage,
                  ],
                );
        },
      ),
      for (final (title, icon, facts) in groups)
        if (facts.any((fact) => fact.$2 != null)) ...[
          const SizedBox(height: NcSpace.lg),
          Row(
            children: [
              Icon(icon, size: 16, color: context.ncMuted),
              const SizedBox(width: NcSpace.xs),
              Text(
                title.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.ncMuted,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          NcGrid(
            minWidth: 140,
            maxColumns: 4,
            itemHeight: 58,
            children: [
              for (final (label, value) in facts)
                if (value != null) _Fact(label: label, value: value),
            ],
          ),
        ],
    ];
  }

  String? _usage(int? total, int? free) {
    if (total == null) return null;
    if (free == null) return formatBytes(total);
    return t('deviceUsage')
        .replaceAll('{used}', formatBytes(total - free))
        .replaceAll('{total}', formatBytes(total))
        .replaceAll('{free}', formatBytes(free));
  }

  static String _cache(int kb) => kb >= 1024
      ? '${(kb / 1024).toStringAsFixed(kb % 1024 == 0 ? 0 : 1)} MB'
      : '$kb KB';

  String _uptime(Duration value) {
    final days = value.inDays;
    final hours = value.inHours % 24;
    final minutes = value.inMinutes % 60;
    if (days > 0) {
      return t('deviceUptimeDays')
          .replaceAll('{d}', '$days')
          .replaceAll('{h}', '$hours');
    }
    return t('deviceUptimeHours')
        .replaceAll('{h}', '$hours')
        .replaceAll('{m}', '$minutes');
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(color: context.ncMuted),
        ),
        const SizedBox(height: 3),
        Tooltip(
          message: value,
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.icon,
    required this.label,
    required this.share,
    required this.detail,
    super.key,
  });

  final IconData icon;
  final String label;
  final double? share;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = share;
    final tone = value == null
        ? NcTone.neutral
        : value >= .9
        ? NcTone.poor
        : value >= .75
        ? NcTone.fair
        : NcTone.good;
    final color = tone == NcTone.neutral ? NcPalette.teal : tone.color;
    return Container(
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: .35),
        borderRadius: const BorderRadius.all(NcRadius.md),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: context.ncMuted),
              const SizedBox(width: NcSpace.xs),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: context.ncMuted,
                  ),
                ),
              ),
              if (value != null)
                Text(
                  '${(value * 100).round()}%',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value ?? 0,
              minHeight: 8,
              color: color,
              backgroundColor: theme.colorScheme.outlineVariant.withValues(
                alpha: .5,
              ),
            ),
          ),
          const SizedBox(height: NcSpace.sm),
          Text(
            detail ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
