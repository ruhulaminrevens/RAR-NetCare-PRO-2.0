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

    const teal = NcPalette.teal;
    const azure = NcPalette.azure;
    const violet = NcPalette.violet;
    const magenta = NcPalette.magenta;
    const amber = NcPalette.amber;
    const coral = NcPalette.coral;
    const lime = NcPalette.lime;
    final groups = <(String, IconData, Color, List<_FactData>)>[
      (
        t('deviceGroupDevice'),
        Icons.smartphone_rounded,
        teal,
        [
          (t('deviceName'), info.name, Icons.badge_outlined, teal),
          (t('deviceModel'), model, Icons.laptop_chromebook_rounded, azure),
          (
            t('deviceOs'),
            join([info.osName, info.osVersion], ' · '),
            Icons.desktop_windows_outlined,
            violet,
          ),
          (t('deviceBuild'), info.osBuild, Icons.tag_rounded, magenta),
          (
            t('deviceSecurityPatch'),
            info.securityPatch,
            Icons.verified_user_outlined,
            lime,
          ),
          (
            t('deviceUptime'),
            info.uptime == null ? null : _uptime(info.uptime!),
            Icons.schedule_rounded,
            amber,
          ),
          (
            t('deviceBattery'),
            battery,
            info.charging == true
                ? Icons.battery_charging_full_rounded
                : Icons.battery_std_rounded,
            NcPalette.good,
          ),
          (t('deviceScreen'), info.screen, Icons.aspect_ratio_rounded, coral),
        ],
      ),
      (
        t('deviceGroupProcessor'),
        Icons.memory_rounded,
        violet,
        [
          (t('deviceCpu'), info.cpu, Icons.memory_rounded, violet),
          (t('deviceCoresLabel'), cores, Icons.grid_view_rounded, azure),
          (
            t('deviceClock'),
            info.maxClockMhz == null || info.maxClockMhz! <= 0
                ? null
                : '${(info.maxClockMhz! / 1000).toStringAsFixed(2)} GHz',
            Icons.speed_rounded,
            amber,
          ),
          (t('deviceCache'), cache, Icons.layers_rounded, magenta),
          (
            t('deviceArch'),
            info.architecture,
            Icons.account_tree_outlined,
            teal,
          ),
          (t('deviceKernel'), info.kernel, Icons.terminal_rounded, lime),
          (
            t('deviceProcesses'),
            info.processes == null ? null : '${info.processes}',
            Icons.view_list_rounded,
            coral,
          ),
          (t('deviceGpu'), info.gpu, Icons.videogame_asset_outlined, magenta),
        ],
      ),
      (
        t('deviceGroupWifi'),
        Icons.wifi_rounded,
        azure,
        [
          (
            t('deviceWifiNow'),
            wifi ?? t('deviceWifiNotConnected'),
            Icons.wifi_rounded,
            azure,
          ),
          (
            t('deviceWifiSupported'),
            supported,
            Icons.network_check_rounded,
            teal,
          ),
          (
            t('deviceWifiAdapter'),
            info.wifiAdapter,
            Icons.router_outlined,
            violet,
          ),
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
            accent: NcPalette.violet,
            label: t('deviceRam'),
            share: info.ramUsedShare,
            detail: _usage(info.ramTotalBytes, info.ramFreeBytes),
          );
          final storage = _UsageBar(
            key: const ValueKey('deviceStorage'),
            icon: Icons.storage_rounded,
            accent: NcPalette.azure,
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
      for (final (title, icon, color, facts) in groups)
        if (facts.any((fact) => fact.$2 != null)) ...[
          const SizedBox(height: NcSpace.lg),
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.all(NcRadius.pill),
                ),
              ),
              const SizedBox(width: NcSpace.sm),
              Icon(icon, size: 16, color: color),
              const SizedBox(width: NcSpace.xs),
              Text(
                title.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          NcGrid(
            minWidth: 150,
            maxColumns: 4,
            spacing: NcSpace.sm,
            itemHeight: 72,
            children: [
              for (final (label, value, factIcon, factColor) in facts)
                if (value != null)
                  _Fact(
                    label: label,
                    value: value,
                    icon: factIcon,
                    color: factColor,
                  ),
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

typedef _FactData = (String label, String? value, IconData icon, Color color);

/// One fact as a small tile: a coloured icon badge, then label and value.
class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Tooltip(
      message: value,
      waitDuration: const Duration(milliseconds: 500),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: NcSpace.sm + 2,
          vertical: NcSpace.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(NcRadius.sm),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: dark ? .14 : .10),
              color.withValues(alpha: dark ? .03 : .02),
            ],
          ),
          border: Border.all(color: color.withValues(alpha: dark ? .28 : .30)),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: dark ? .20 : .16),
                borderRadius: const BorderRadius.all(Radius.circular(10)),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: NcSpace.sm),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: context.ncMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.icon,
    required this.accent,
    required this.label,
    required this.share,
    required this.detail,
    super.key,
  });

  final IconData icon;
  final Color accent;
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: .14),
            accent.withValues(alpha: .03),
          ],
        ),
        borderRadius: const BorderRadius.all(NcRadius.md),
        border: Border.all(color: accent.withValues(alpha: .30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .18),
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: NcSpace.sm),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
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
