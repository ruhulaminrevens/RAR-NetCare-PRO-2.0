import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/isp_report.dart';
import '../core/network_labels.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/network_profile.dart';
import '../models/speed_test_result.dart';
import '../services/storage_service.dart';
import '../widgets/isp_compare.dart';
import '../widgets/ip_type_card.dart';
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
    this.onSaveWan,
    super.key,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final List<SpeedTestResult> history;
  final bool loading;
  final Future<void> Function() onRefresh;
  final StorageService storage;
  final Future<void> Function(String wan)? onSaveWan;

  @override
  Widget build(BuildContext context) {
    final info = snapshot?.publicInfo;
    final provider = info?.providerName;
    final groups = <String, List<SpeedTestResult>>{};
    for (final result in history) {
      final name = result.isp?.trim();
      if (name == null || name.isEmpty) continue;
      groups.putIfAbsent(name, () => []).add(result);
    }
    final mine = provider == null ? null : groups[provider];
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
              padding: ncPagePadding(context),
              children: [
                _ProviderCard(strings: strings, snapshot: snapshot),
                NcSectionLabel(strings.t('ipCardTitle')),
                IpTypeCard(
                  strings: strings,
                  snapshot: snapshot,
                  results: mine ?? const [],
                  onSaveWan: onSaveWan,
                ),
                const SizedBox(height: NcSpace.xl),
                IspCompareCard(
                  strings: strings,
                  storage: storage,
                  history: history,
                  current: provider,
                  city: info?.city,
                  countryCode: info?.countryCode,
                ),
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
        child: NcEmptyState(
          icon: Icons.cell_tower_rounded,
          message: strings.t('ispUnknown'),
        ),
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
                size: NcIconSize.page,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.providerName ?? strings.t('unknown'),
                      style: theme.textTheme.titleLarge,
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
                label: strings.t('ipTypeLabel'),
                value: strings.t('ipv_${ipVerdict(snapshot).name}'),
                icon: Icons.public_rounded,
              ),
              NcStat(
                label: strings.t('timezone'),
                value: info.timezone ?? '—',
                icon: Icons.schedule_rounded,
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
      return NcCard(
        child: NcEmptyState(
          icon: Icons.speed_rounded,
          message: strings.t('noTestsForIsp'),
        ),
      );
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
