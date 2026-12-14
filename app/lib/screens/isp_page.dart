import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/isp_report.dart';
import '../core/network_labels.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/network_profile.dart';
import '../models/speed_test_result.dart';
import '../services/storage_service.dart';
import '../widgets/isp_insights.dart';
import 'section_scaffold.dart';

/// The ISP tab: who provides this connection, what kind of IP it gives, and
/// how it has performed in the tests saved on this device.
class IspPage extends StatelessWidget {
  const IspPage({
    required this.strings,
    required this.snapshot,
    required this.history,
    required this.loading,
    required this.onRefresh,
    required this.storage,
    super.key,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final List<SpeedTestResult> history;
  final bool loading;
  final Future<void> Function() onRefresh;
  final StorageService storage;

  @override
  Widget build(BuildContext context) {
    final info = snapshot?.publicInfo;
    final provider = info?.providerName;
    final pad = NcSpace.page(MediaQuery.sizeOf(context).width);
    final groups = <String, List<SpeedTestResult>>{};
    for (final result in history) {
      final name = result.isp?.trim();
      if (name == null || name.isEmpty) continue;
      groups.putIfAbsent(name, () => []).add(result);
    }
    final mine = provider == null ? null : groups.remove(provider);
    final others = groups.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final bestOverall = history
        .map((result) => result.downloadMbps ?? 0)
        .fold<double>(0, (best, value) => value > best ? value : best);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeaderBar(
          title: strings.t('navIsp'),
          subtitle: strings.t('ispSubtitle'),
          icon: Icons.business_rounded,
          accent: NcAccent.isp,
          trailing: IconButton(
            tooltip: strings.t('refresh'),
            onPressed: loading ? null : onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView(
              padding: EdgeInsets.fromLTRB(pad, NcSpace.sm, pad, 120),
              children: [
                _ProviderCard(strings: strings, snapshot: snapshot),
                NcSectionLabel(strings.t('ispYourRecord')),
                _RecordCard(
                  strings: strings,
                  results: mine ?? const [],
                  scale: bestOverall,
                ),
                if (mine != null && mine.length > 1) ...[
                  NcSectionLabel(strings.t('dayPartTitle')),
                  DayPartCard(strings: strings, summary: IspSummary.of(mine)),
                ],
                if (provider != null) ...[
                  NcSectionLabel(strings.t('ispMyNotes')),
                  IspNotesCard(
                    strings: strings,
                    provider: provider,
                    asn: info?.asn,
                    location: info?.locationLabel,
                    results: mine ?? const [],
                    storage: storage,
                  ),
                ],
                if (others.isNotEmpty) ...[
                  NcSectionLabel(strings.t('ispOtherProviders')),
                  for (final entry in others.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: NcSpace.md),
                      child: _OtherProviderRow(
                        name: entry.key,
                        results: entry.value,
                        scale: bestOverall,
                        strings: strings,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({required this.strings, required this.snapshot});

  final AppStrings strings;
  final NetworkSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final info = snapshot?.publicInfo;
    final theme = Theme.of(context);
    if (info == null) {
      return NcCard(
        accent: NcAccent.isp.color,
        child: Text(strings.t('ispUnknown')),
      );
    }
    final version = info.version;
    return NcCard(
      accent: NcAccent.isp.color,
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const NcIconBadge(
                icon: Icons.cell_tower_rounded,
                accent: NcAccent.isp,
                size: 52,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.providerName ?? strings.t('unknown'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (info.asn != null)
                          NcTag('AS${info.asn}', color: NcPalette.magenta),
                        if (version != null && version.isNotEmpty)
                          NcTag(version, color: NcPalette.violet),
                        if (snapshot!.hasVpn)
                          NcTag(strings.t('vpn'), color: NcPalette.amber),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.lg),
          NcGrid(
            minWidth: 160,
            children: [
              NcStat(
                label: strings.t('ipAccess'),
                value: ipAccessLabel(strings, snapshot!.ipAccessType),
                icon: Icons.public_rounded,
              ),
              NcStat(
                label: strings.t('ipStability'),
                value: ipStabilityLabel(strings, snapshot),
                icon: Icons.history_toggle_off_rounded,
              ),
              NcStat(
                label: strings.t('ispLocation'),
                value: info.locationLabel ?? '—',
                icon: Icons.place_rounded,
              ),
              NcStat(
                label: strings.t('ispDomain'),
                value: info.domain ?? '—',
                icon: Icons.language_rounded,
              ),
              if (info.edge != null)
                NcStat(
                  label: strings.t('cdnEdge'),
                  value: info.edge!,
                  icon: Icons.hub_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.strings,
    required this.results,
    required this.scale,
  });

  final AppStrings strings;
  final List<SpeedTestResult> results;
  final double scale;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return NcCard(child: Text(strings.t('noTestsForIsp')));
    }
    final downloads = results
        .map((result) => result.downloadMbps)
        .whereType<double>()
        .toList();
    final pings = results.map((result) => result.pingMs).whereType<double>();
    final average = downloads.isEmpty
        ? null
        : downloads.reduce((a, b) => a + b) / downloads.length;
    final best = downloads.isEmpty
        ? null
        : downloads.reduce((a, b) => a > b ? a : b);
    final ping = pings.isEmpty
        ? null
        : pings.reduce((a, b) => a + b) / pings.length;
    final ordered = [...results]
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return NcCard(
      accent: NcAccent.isp.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcGrid(
            minWidth: 120,
            children: [
              NcStat(label: strings.t('testsRun'), value: '${results.length}'),
              NcStat(
                label: strings.t('averageDownload'),
                value: average?.toStringAsFixed(1) ?? '—',
                unit: 'Mbps',
                tone: NcTone.throughput(average),
              ),
              NcStat(
                label: strings.t('bestDownload'),
                value: best?.toStringAsFixed(1) ?? '—',
                unit: 'Mbps',
                tone: NcTone.throughput(best),
              ),
              NcStat(
                label: strings.t('averagePing'),
                value: ping?.toStringAsFixed(0) ?? '—',
                unit: 'ms',
                tone: NcTone.latency(ping),
              ),
            ],
          ),
          if (ordered.length > 1) ...[
            const SizedBox(height: NcSpace.lg),
            NcSparkline(
              values: [for (final result in ordered) result.downloadMbps],
              color: NcPalette.magenta,
              height: 48,
            ),
          ],
        ],
      ),
    );
  }
}

class _OtherProviderRow extends StatelessWidget {
  const _OtherProviderRow({
    required this.name,
    required this.results,
    required this.scale,
    required this.strings,
  });

  final String name;
  final List<SpeedTestResult> results;
  final double scale;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final downloads = results
        .map((result) => result.downloadMbps)
        .whereType<double>()
        .toList();
    final average = downloads.isEmpty
        ? 0.0
        : downloads.reduce((a, b) => a + b) / downloads.length;
    final share = scale <= 0 ? 0.0 : (average / scale).clamp(0.0, 1.0);
    final theme = Theme.of(context);
    return NcCard(
      padding: const EdgeInsets.all(NcSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text(
                '${average.toStringAsFixed(1)} Mbps · ${results.length} ${strings.t('testsRun')}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.ncMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          ClipRRect(
            borderRadius: const BorderRadius.all(NcRadius.pill),
            child: Stack(
              children: [
                Container(height: 8, color: context.ncLine),
                FractionallySizedBox(
                  widthFactor: share,
                  child: Container(
                    height: 8,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [NcPalette.violet, NcPalette.magenta],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
