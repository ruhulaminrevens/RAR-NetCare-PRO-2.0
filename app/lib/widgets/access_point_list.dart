import 'package:material_ui/material_ui.dart';

import '../core/channel_planner.dart';
import '../core/signal_insights.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';

typedef Translate = String Function(String key);

/// One Wi-Fi access point from a scan.
class AccessPoint {
  const AccessPoint({
    required this.ssid,
    required this.rssi,
    required this.frequency,
    this.role,
    this.ageSeconds,
  });

  final String? ssid;
  final int? rssi;
  final int? frequency;

  /// `connected`, `sameChannel`, `overlap` or null.
  final String? role;
  final int? ageSeconds;

  bool get connected => role == 'connected';
  String? get band => wifiBand(frequency);
  int? get channel => wifiChannel(frequency);
  bool get hidden => ssid == null || ssid!.trim().isEmpty;
}

enum AccessPointSort { signal, channel, name }

/// Orders access points: the connected one first, then by [sort].
List<AccessPoint> sortAccessPoints(
  List<AccessPoint> points,
  AccessPointSort sort,
) {
  int bySignal(AccessPoint a, AccessPoint b) =>
      (b.rssi ?? -200).compareTo(a.rssi ?? -200);
  final sorted = [...points]
    ..sort((a, b) {
      if (a.connected != b.connected) return a.connected ? -1 : 1;
      final order = switch (sort) {
        AccessPointSort.signal => bySignal(a, b),
        AccessPointSort.channel => (a.channel ?? 999).compareTo(
          b.channel ?? 999,
        ),
        AccessPointSort.name =>
          a.hidden != b.hidden
              ? (a.hidden ? 1 : -1)
              : (a.ssid ?? '').toLowerCase().compareTo(
                  (b.ssid ?? '').toLowerCase(),
                ),
      };
      return order == 0 ? bySignal(a, b) : order;
    });
  return sorted;
}

/// The scanned access points as a filterable, sortable list with signal bars,
/// band and channel tags, and the connected network pinned on top.
class AccessPointList extends StatefulWidget {
  const AccessPointList({
    required this.t,
    required this.points,
    required this.band,
    required this.onBand,
    this.showSameChannel = true,
    this.showOverlap = true,
    this.insights,
    super.key,
  });

  final Translate t;
  final List<AccessPoint> points;

  /// `all`, `2.4 GHz`, `5 GHz` or `6 GHz`.
  final String band;
  final ValueChanged<String> onBand;

  /// Whether same-channel counts are known (a connected channel exists).
  final bool showSameChannel;

  /// Whether overlap counts are known (the channel width was reported).
  final bool showOverlap;

  /// Shown between the controls and the list, such as channel health.
  final Widget? insights;

  bool get showRoles => showSameChannel || showOverlap;

  @override
  State<AccessPointList> createState() => _AccessPointListState();
}

class _AccessPointListState extends State<AccessPointList> {
  static const _collapsedCount = 10;
  AccessPointSort _sort = AccessPointSort.signal;
  bool _showAll = false;

  String t(String key) => widget.t(key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inBand = widget.points
        .where((point) => widget.band == 'all' || point.band == widget.band)
        .toList();
    final sorted = sortAccessPoints(inBand, _sort);
    final visible = _showAll || sorted.length <= _collapsedCount + 2
        ? sorted
        : sorted.take(_collapsedCount).toList();
    final same = inBand.where((p) => p.role == 'sameChannel').length;
    final overlap = inBand.where((p) => p.role == 'overlap').length;
    final ages = widget.points.map((p) => p.ageSeconds).whereType<int>();
    final freshest = ages.isEmpty ? null : ages.reduce((a, b) => a < b ? a : b);
    int count(String band) => widget.points.where((p) => p.band == band).length;

    return NcCard(
      accent: NcAccent.nearby.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const NcIconBadge(
                icon: Icons.router_rounded,
                accent: NcAccent.nearby,
                size: 36,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('accessPoints'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (freshest != null)
                      Text(
                        t('scanAge').replaceAll('{s}', '$freshest'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                  ],
                ),
              ),
              NcTag('${inBand.length}', color: NcPalette.violet),
            ],
          ),
          if (widget.showRoles) ...[
            const SizedBox(height: NcSpace.md),
            Row(
              children: [
                if (widget.showSameChannel)
                  Expanded(
                    child: _MiniStat(
                      label: t('sameChannel'),
                      value: same,
                      color: same == 0 ? NcPalette.good : NcPalette.amber,
                    ),
                  ),
                if (widget.showSameChannel && widget.showOverlap)
                  const SizedBox(width: NcSpace.sm),
                if (widget.showOverlap)
                  Expanded(
                    child: _MiniStat(
                      label: t('overlap'),
                      value: overlap,
                      color: overlap == 0 ? NcPalette.good : NcPalette.coral,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: NcSpace.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in ['all', '2.4 GHz', '5 GHz', '6 GHz'])
                  Padding(
                    padding: const EdgeInsets.only(right: NcSpace.sm),
                    child: ChoiceChip(
                      label: Text(
                        '${option == 'all' ? t('allBands') : option} · '
                        '${option == 'all' ? widget.points.length : count(option)}',
                      ),
                      selected: widget.band == option,
                      onSelected: (_) => widget.onBand(option),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: NcSpace.sm),
          Row(
            children: [
              Icon(Icons.sort_rounded, size: 18, color: context.ncMuted),
              const SizedBox(width: 6),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<AccessPointSort>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: AccessPointSort.signal,
                        label: Text(t('sortSignal')),
                      ),
                      ButtonSegment(
                        value: AccessPointSort.channel,
                        label: Text(t('sortChannel')),
                      ),
                      ButtonSegment(
                        value: AccessPointSort.name,
                        label: Text(t('sortName')),
                      ),
                    ],
                    selected: {_sort},
                    onSelectionChanged: (value) =>
                        setState(() => _sort = value.first),
                  ),
                ),
              ),
            ],
          ),
          if (widget.insights case final insights?) insights,
          const SizedBox(height: NcSpace.md),
          if (inBand.isEmpty)
            Text(t('noneInBand'))
          else
            for (final point in visible)
              Padding(
                padding: const EdgeInsets.only(bottom: NcSpace.sm),
                child: _AccessPointTile(
                  t: widget.t,
                  point: point,
                  freshest: freshest,
                  showRole:
                      point.connected ||
                      (point.role == 'sameChannel' && widget.showSameChannel) ||
                      (point.role == 'overlap' && widget.showOverlap),
                ),
              ),
          if (sorted.length > visible.length || _showAll)
            if (sorted.length > _collapsedCount + 2)
              TextButton.icon(
                onPressed: () => setState(() => _showAll = !_showAll),
                icon: Icon(
                  _showAll
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
                label: Text(
                  _showAll
                      ? t('showFewerAps')
                      : t('showAllAps').replaceAll('{n}', '${sorted.length}'),
                ),
              ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: const BorderRadius.all(NcRadius.sm),
      border: Border.all(color: color.withValues(alpha: .30)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
        Text(
          '$value',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: color, fontWeight: FontWeight.w900),
        ),
      ],
    ),
  );
}

class _AccessPointTile extends StatelessWidget {
  const _AccessPointTile({
    required this.t,
    required this.point,
    required this.showRole,
    this.freshest,
  });

  final Translate t;
  final AccessPoint point;
  final bool showRole;

  /// Age of the newest sample in the scan, shown once in the header.
  final int? freshest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = wifiLevel(point.rssi);
    final tone = NcTone.wifiRssi(point.rssi);
    final role = point.role;
    final roleColor = switch (role) {
      'connected' => NcPalette.teal,
      'sameChannel' => NcPalette.amber,
      'overlap' => NcPalette.coral,
      _ => null,
    };
    final bandColor = switch (point.band) {
      '2.4 GHz' => NcPalette.azure,
      '5 GHz' => NcPalette.violet,
      '6 GHz' => NcPalette.magenta,
      _ => NcPalette.idle,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(NcRadius.md),
        color: point.connected
            ? NcPalette.teal.withValues(alpha: .10)
            : context.ncLine.withValues(alpha: .25),
        border: Border.all(
          color: point.connected
              ? NcPalette.teal.withValues(alpha: .55)
              : context.ncLine.withValues(alpha: .6),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: NcSignalBars(
              level: level.bars,
              color: tone.color,
              height: 20,
            ),
          ),
          const SizedBox(width: NcSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (point.connected) ...[
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: NcPalette.teal,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        point.hidden ? t('hiddenNetwork') : point.ssid!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontStyle: point.hidden
                              ? FontStyle.italic
                              : FontStyle.normal,
                          color: point.hidden ? context.ncMuted : null,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (point.band case final band?)
                      NcTag(band, color: bandColor),
                    if (point.channel case final channel?)
                      NcTag('${t('channelShort')} $channel', color: bandColor),
                    if (showRole && role != null && roleColor != null)
                      NcTag(t(role), color: roleColor),
                    if ((point.ageSeconds ?? 0) - (freshest ?? 0) > 30)
                      NcTag(
                        t('scanAge').replaceAll('{s}', '${point.ageSeconds}'),
                        color: NcPalette.idle,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: NcSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                point.rssi == null ? '—' : '${point.rssi}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: tone.color,
                ),
              ),
              Text(
                level == SignalLevel.unknown ? 'dBm' : t(level.key),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: context.ncMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
