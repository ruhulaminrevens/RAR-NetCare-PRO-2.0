import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/app_strings.dart';
import '../core/latency_verdict.dart';
import '../core/network_labels.dart';
import '../measurement.dart';
import '../models/ip_intelligence.dart';
import '../models/network_profile.dart';
import '../models/speed_test_result.dart';
import '../services/speed_test_service.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../widgets/netcare_widgets.dart';
import '../widgets/speed_uses_card.dart';
import '../widgets/device_info_card.dart';
import '../services/device_info_service.dart';

class SpeedPage extends StatefulWidget {
  const SpeedPage({
    required this.strings,
    required this.target,
    required this.snapshot,
    required this.loadingNetwork,
    required this.onRefreshNetwork,
    required this.onResult,
    this.onOpenFullCheck,
    this.hero,
    this.recent = const [],
    this.onOpenRecords,
    this.deviceInfo,
    super.key,
  });

  final AppStrings strings;
  final Target target;
  final NetworkSnapshot? snapshot;
  final bool loadingNetwork;
  final Future<void> Function() onRefreshNetwork;
  final Future<void> Function(SpeedTestResult result) onResult;
  final VoidCallback? onOpenFullCheck;

  /// Shown above the speed test, for the Home tab's live summary.
  final Widget? hero;

  /// Saved tests, newest first, for the Recent tests card under the gauge.
  final List<SpeedTestResult> recent;
  final VoidCallback? onOpenRecords;

  /// Reads this device's details for the card at the bottom of Home.
  final DeviceInfoService? deviceInfo;

  @override
  State<SpeedPage> createState() => _SpeedPageState();
}

class _SpeedPageState extends State<SpeedPage> {
  final SpeedTestService _speedTest = SpeedTestService();
  SpeedTestMode _mode = SpeedTestMode.balanced;
  SpeedTestResult? _result;
  bool _running = false;
  double _progress = 0;
  String _stage = 'Ready';
  String? _error;
  bool _showPublicIp = false;

  @override
  void dispose() {
    _speedTest.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    if (_running) return;
    setState(() {
      _running = true;
      _progress = 0;
      _stage = widget.strings.t('checking');
      _error = null;
    });
    try {
      final snapshot = widget.snapshot;
      final result = await _speedTest.run(
        mode: _mode,
        target: widget.target,
        localIp: snapshot?.activeLocalIp ?? snapshot?.wifiIp,
        gateway: snapshot?.gateway,
        publicInfo: snapshot?.publicInfo,
        connectionType: connectionLabel(widget.strings, snapshot),
        ipAccessType: snapshot?.ipAccessType.name,
        ipStability: snapshot?.ipStability.name,
        onStage: (stage) {
          if (!mounted) return;
          setState(() {
            _stage = widget.strings.t(stage.name);
            _progress = stage.progress;
          });
        },
      );
      if (!mounted) return;
      setState(() => _result = result);
      await widget.onResult(result);
    } on SpeedTestCancelled {
      if (!mounted) return;
      setState(() => _error = widget.strings.t('cancelled'));
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _error = '${widget.strings.t('testFailed')}: $error');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  void _cancel() {
    _speedTest.cancel();
    setState(() {
      _error = widget.strings.t('cancelled');
    });
  }

  Future<void> _copyPublicIp(String? ip) async {
    if (ip == null || ip.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: ip.trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(widget.strings.t('ipCopied'))));
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final payload = _mode.forTarget(widget.target).size * 2;
    final publicInfo = widget.snapshot?.publicInfo ?? _result?.publicInfo;
    return RefreshIndicator(
      onRefresh: widget.onRefreshNetwork,
      child: ListView(
        key: const PageStorageKey('homePage'),
        padding: ncPagePadding(context, top: NcSpace.lg),
        children: [
          if (widget.hero != null) ...[widget.hero!, const SizedBox(height: 6)],
          NcSectionLabel(
            strings.t('speedTest'),
            trailing: widget.onOpenFullCheck == null
                ? null
                : TextButton.icon(
                    onPressed: widget.onOpenFullCheck,
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: Text(strings.t('fullCheck')),
                  ),
          ),
          if (widget.hero == null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text(
                strings.isBangla
                    ? 'Wi-Fi, mobile data ও LAN-এর বাস্তব speed, IP এবং connection health দেখুন'
                    : 'Measure real Wi-Fi, mobile-data, and LAN speed, IP, and connection health',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 780;
              final gauge = SectionCard(
                child: Column(
                  children: [
                    SpeedGauge(
                      value: _result?.downloadMbps,
                      label: _running ? _stage : strings.t('download'),
                      progress: _progress,
                      running: _running,
                    ),
                    if (_running)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: LinearProgressIndicator(value: _progress),
                      ),
                    const SizedBox(height: 14),
                    if (widget.target.isPublic)
                      SegmentedButton<SpeedTestMode>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: SpeedTestMode.quick,
                            label: Text(strings.t('quick')),
                          ),
                          ButtonSegment(
                            value: SpeedTestMode.balanced,
                            label: Text(strings.t('balanced')),
                          ),
                          ButtonSegment(
                            value: SpeedTestMode.deep,
                            label: Text(strings.t('deep')),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: _running
                            ? null
                            : (values) => setState(() => _mode = values.first),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      '${strings.t('dataUse')}: $payload MiB',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (widget.target.isDemo)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(strings.t('demoDescription')),
                      ),
                    if (widget.snapshot?.isMobile == true) ...[
                      const SizedBox(height: 12),
                      NcNotice(
                        icon: Icons.signal_cellular_alt_rounded,
                        text: strings.t('mobileDataWarning'),
                        tone: NcTone.fair,
                      ),
                    ],
                    const SizedBox(height: 16),
                    // The main action, but never wider than a button
                    // should be on a laptop or desktop.
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: NcButton.maxWidth,
                        ),
                        child: FilledButton.icon(
                          onPressed: _running ? _cancel : _start,
                          icon: Icon(
                            _running
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(
                            _running
                                ? strings.t('stopTest')
                                : strings.t('startTest'),
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFFF6B6B)),
                      ),
                    ],
                  ],
                ),
              );
              final uses = SpeedUsesCard(strings: strings, result: _result);
              // Wide screens: the gauge on the left, the four results as a
              // 2 x 2 block with what they mean underneath on the right.
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              gauge,
                              const SizedBox(height: NcSpace.gap),
                              _RecentTests(
                                strings: strings,
                                recent: widget.recent,
                                onOpenRecords: widget.onOpenRecords,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: NcSpace.gap),
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _ResultMetrics(
                                strings: strings,
                                result: _result,
                                maxColumns: 2,
                              ),
                              const SizedBox(height: NcSpace.gap),
                              uses,
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        gauge,
                        const SizedBox(height: NcSpace.gap),
                        _ResultMetrics(strings: strings, result: _result),
                        const SizedBox(height: NcSpace.gap),
                        uses,
                      ],
                    );
            },
          ),
          if (_result != null) ...[
            const SizedBox(height: NcSpace.gap),
            _TestFactsCard(strings: strings, result: _result!),
          ],
          NcSectionLabel(strings.t('connectionDetails')),
          Builder(
            builder: (context) {
              final ip = _IpIntelligenceCard(
                strings: strings,
                info: publicInfo,
                snapshot: widget.snapshot,
                loading: widget.loadingNetwork,
                showPublicIp: _showPublicIp,
                onTogglePublicIp: () {
                  setState(() => _showPublicIp = !_showPublicIp);
                },
                onCopyPublicIp: () => _copyPublicIp(publicInfo?.ip),
              );
              final network = _NetworkSnapshotCard(
                strings: strings,
                snapshot: widget.snapshot,
                loading: widget.loadingNetwork,
                onRefresh: widget.onRefreshNetwork,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ip,
                  const SizedBox(height: NcSpace.gap),
                  network,
                ],
              );
            },
          ),
          NcSectionLabel(strings.t('thisDeviceLabel')),
          DeviceInfoCard(strings: strings, service: widget.deviceInfo),
        ],
      ),
    );
  }
}

/// The last few saved tests, so the column under the gauge on a wide
/// screen carries something useful instead of empty space.
class _RecentTests extends StatelessWidget {
  const _RecentTests({
    required this.strings,
    required this.recent,
    required this.onOpenRecords,
  });

  final AppStrings strings;
  final List<SpeedTestResult> recent;
  final VoidCallback? onOpenRecords;

  static String _when(DateTime time) {
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${local.day} ${months[local.month - 1]}, '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = recent.take(3).toList();
    String reading(double? value) => value?.toStringAsFixed(1) ?? '—';
    return NcCard(
      key: const ValueKey('recentTests'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcCardHeader(
            title: strings.t('recentTests'),
            icon: Icons.history_rounded,
            accent: NcAccent.records,
            trailing: onOpenRecords == null
                ? null
                : TextButton(
                    onPressed: onOpenRecords,
                    child: Text(strings.t('seeAllRecords')),
                  ),
          ),
          const SizedBox(height: NcSpace.md),
          if (shown.isEmpty)
            Text(
              strings.t('recentTestsEmpty'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.ncMuted,
              ),
            )
          else
            for (final (index, result) in shown.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: NcSpace.sm),
                decoration: BoxDecoration(
                  border: index == shown.length - 1
                      ? null
                      : Border(
                          bottom: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _when(result.timestamp),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                    ),
                    _Reading(
                      icon: Icons.south_rounded,
                      value: '${reading(result.downloadMbps)} Mbps',
                      color: NcPalette.teal,
                    ),
                    const SizedBox(width: NcSpace.md),
                    _Reading(
                      icon: Icons.north_rounded,
                      value: '${reading(result.uploadMbps)} Mbps',
                      color: NcPalette.violet,
                    ),
                    const SizedBox(width: NcSpace.md),
                    _Reading(
                      icon: Icons.timer_outlined,
                      value: '${result.pingMs?.round() ?? '—'} ms',
                      color: NcTone.latency(result.pingMs).color,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading({
    required this.icon,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ResultMetrics extends StatelessWidget {
  const _ResultMetrics({
    required this.strings,
    required this.result,
    this.maxColumns,
  });

  final AppStrings strings;
  final SpeedTestResult? result;
  final int? maxColumns;

  @override
  Widget build(BuildContext context) {
    String speed(double? value) => value?.toStringAsFixed(1) ?? '—';
    // Two compact columns on phones, four in a row on wide screens, so the
    // four results fit on one screen without empty space inside each card.
    return NcGrid(
      minWidth: 150,
      maxColumns: maxColumns,
      children: [
        MetricTile(
          label: strings.t('download'),
          value: speed(result?.downloadMbps),
          unit: strings.t('mbps'),
          icon: Icons.download_rounded,
          tone: NcTone.throughput(result?.downloadMbps),
          caption: result?.downloadMbps == null
              ? null
              : megabytesPerSecond(result?.downloadMbps),
        ),
        MetricTile(
          label: strings.t('upload'),
          value: speed(result?.uploadMbps),
          unit: strings.t('mbps'),
          icon: Icons.upload_rounded,
          tone: NcTone.throughput(result?.uploadMbps),
          caption: result?.uploadMbps == null
              ? null
              : megabytesPerSecond(result?.uploadMbps),
        ),
        MetricTile(
          label: strings.t('latency'),
          value: speed(result?.pingMs),
          unit: strings.t('ms'),
          icon: Icons.network_ping_rounded,
          tone: NcTone.latency(result?.pingMs),
        ),
        MetricTile(
          label: strings.t('jitter'),
          value: speed(result?.jitterMs),
          unit: strings.t('ms'),
          icon: Icons.show_chart_rounded,
          tone: NcTone.latency(result?.jitterMs, good: 10, fair: 30),
        ),
      ],
    );
  }
}

class _IpIntelligenceCard extends StatelessWidget {
  const _IpIntelligenceCard({
    required this.strings,
    required this.info,
    required this.snapshot,
    required this.loading,
    required this.showPublicIp,
    required this.onTogglePublicIp,
    required this.onCopyPublicIp,
  });

  final AppStrings strings;
  final PublicIpInfo? info;
  final NetworkSnapshot? snapshot;
  final bool loading;
  final bool showPublicIp;
  final VoidCallback onTogglePublicIp;
  final VoidCallback onCopyPublicIp;

  @override
  Widget build(BuildContext context) {
    final verdict = ipVerdict(snapshot);
    final org = info?.organization?.trim();
    // The organization only adds something when it differs from the ISP.
    final organization = org == null || org.isEmpty || org == info?.providerName
        ? null
        : org;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NcCardHeader(
            icon: Icons.public_rounded,
            accent: NcAccent.isp,
            title: strings.isBangla
                ? 'পাবলিক IP ও ISP'
                : 'Public IP and provider',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                IconButton(
                  tooltip: strings.t(showPublicIp ? 'hideIp' : 'showIp'),
                  onPressed: info?.ip.isNotEmpty == true
                      ? onTogglePublicIp
                      : null,
                  icon: Icon(
                    showPublicIp
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
                IconButton(
                  tooltip: strings.t('copyIp'),
                  onPressed: info?.ip.isNotEmpty == true
                      ? onCopyPublicIp
                      : null,
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: NcSpace.lg),
          NcGrid(
            minWidth: 150,
            children: [
              NcStat(
                label: strings.t('publicIp'),
                value: info?.ip == null
                    ? '—'
                    : showPublicIp
                    ? info!.ip
                    : maskIpAddress(info!.ip),
                icon: Icons.language_rounded,
              ),
              NcStat(
                label: strings.t('provider'),
                value: info?.providerName ?? '—',
                icon: Icons.cell_tower_rounded,
              ),
              NcStat(
                label: strings.t('ipTypeLabel'),
                value: strings.t('ipv_${verdict.name}'),
                tone: switch (verdict) {
                  IpVerdict.dedicated ||
                  IpVerdict.publicDynamic ||
                  IpVerdict.publicNew => NcTone.good,
                  IpVerdict.shared || IpVerdict.mobile => NcTone.fair,
                  IpVerdict.unknown => NcTone.neutral,
                },
                icon: Icons.verified_user_outlined,
              ),
              NcStat(
                label: strings.t('asn'),
                value: info?.asn == null ? '—' : 'AS${info!.asn}',
                icon: Icons.hub_outlined,
              ),
              NcStat(
                label: strings.t('providerLocation'),
                value: info?.locationLabel ?? '—',
                icon: Icons.place_outlined,
              ),
              NcStat(
                label: strings.t('ipVersion'),
                value: info?.version ?? '—',
                icon: Icons.numbers_rounded,
              ),
              if (organization != null)
                NcStat(
                  label: strings.t('organization'),
                  value: organization,
                  icon: Icons.apartment_rounded,
                ),
            ],
          ),
          const SizedBox(height: NcSpace.lg),
          Text(
            strings.t('locationHint'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.ncMuted),
          ),
        ],
      ),
    );
  }
}

class _TestFactsCard extends StatelessWidget {
  const _TestFactsCard({required this.strings, required this.result});

  final AppStrings strings;
  final SpeedTestResult result;

  @override
  Widget build(BuildContext context) {
    final score = result.healthScore;
    final raw = result.measurement;
    final latency = raw?['https_or_loopback_http_latency'] as Map?;
    final rise = loadedRise(latency);
    final riseTone = rise == null ? null : loadedTone(rise);
    String latencyValue(String key) {
      final value = (latency?[key] as Map?)?['median_ms'] as num?;
      return value == null ? '—' : '${value.toStringAsFixed(1)} ms';
    }

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NcCardHeader(
            icon: Icons.fact_check_outlined,
            accent: NcAccent.wifi,
            title: strings.t('testFacts'),
            trailing: score == null
                ? null
                : StatusPill(
                    label: '$score/100 · ${_healthGradeLabel(strings, result)}',
                    positive: score >= 75,
                    color: _healthColor(score),
                  ),
          ),
          const SizedBox(height: NcSpace.sm),
          NcInfoRow(
            label: strings.t('connection'),
            value: result.connectionType ?? '—',
          ),
          NcInfoRow(label: strings.t('server'), value: result.server ?? '—'),
          NcInfoRow(
            label: strings.t('dataTransferred'),
            value: '${result.transferredMegabytes.toStringAsFixed(1)} MiB',
          ),
          NcInfoRow(
            label: strings.t('duration'),
            value: '${result.testDurationSeconds.toStringAsFixed(1)} s',
          ),
          NcInfoRow(
            label: strings.t('requestLoss'),
            value: result.packetLossPercent == null
                ? '—'
                : '${result.packetLossPercent!.toStringAsFixed(1)}%',
          ),
          NcInfoRow(
            label: strings.t('latencyMethod'),
            value: strings.t('latencyMethodValue'),
          ),
          if (latency != null) ...[
            NcInfoRow(
              label: strings.t('downloadLatency'),
              value: latencyValue('during_download_request'),
            ),
            NcInfoRow(
              label: strings.t('uploadLatency'),
              value: latencyValue('during_upload_request'),
            ),
          ],
          if (rise != null && riseTone != null) ...[
            NcInfoRow(
              label: strings.t('loadedLatency'),
              value: '+${rise.round()} ms',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                strings
                    .t(switch (riseTone) {
                      NcTone.good => 'loadedGood',
                      NcTone.fair => 'loadedFair',
                      _ => 'loadedPoor',
                    })
                    .replaceAll('{ms}', '+${rise.round()} ms'),
                style: TextStyle(
                  color: riseTone.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (score != null)
            NcInfoRow(
              label: strings.t('healthBreakdown'),
              value:
                  '${strings.t('speedQuality')} ${result.speedHealthScore}/40 · '
                  '${strings.t('responsiveness')} '
                  '${result.responsivenessHealthScore}/30 · '
                  '${strings.t('stabilityQuality')} '
                  '${result.stabilityHealthScore}/30',
              last: true,
            ),
          const SizedBox(height: 10),
          if (result.mode == 'local_demo')
            Text(strings.t('demoDescription'))
          else if ((raw?['upload'] as Map?)?['basis'] ==
              'client_request_window_receipt_verified')
            Text(strings.t('uploadTiming')),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: result.toPrettyJson()),
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(strings.t('copied'))));
            },
            icon: const Icon(Icons.copy_rounded),
            label: Text(strings.t('copyReport')),
          ),
        ],
      ),
    );
  }
}

class _NetworkSnapshotCard extends StatelessWidget {
  const _NetworkSnapshotCard({
    required this.strings,
    required this.snapshot,
    required this.loading,
    required this.onRefresh,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final bool loading;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final activeIp = snapshot?.activeLocalIp ?? snapshot?.wifiIp;
    final localAddresses = snapshot?.localAddresses ?? const <String>[];
    final hasTailscale = snapshot?.tailscaleDetected == true;
    final tailscaleAddresses = hasTailscale
        ? localAddresses.where(_isTailscaleAddress).toList()
        : const <String>[];
    final ipv6Addresses = localAddresses
        .where(
          (address) =>
              address.contains(':') &&
              !(hasTailscale && _isTailscaleAddress(address)),
        )
        .toList();
    final otherIpv4 = localAddresses
        .where(
          (address) =>
              address.contains('.') &&
              address != activeIp &&
              !(hasTailscale && _isTailscaleAddress(address)),
        )
        .toList();
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NcCardHeader(
            icon: Icons.lan_rounded,
            accent: NcAccent.home,
            title: strings.t('networkSnapshot'),
            trailing: IconButton(
              tooltip: strings.t('refresh'),
              onPressed: loading ? null : onRefresh,
              icon: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
          ),
          const SizedBox(height: NcSpace.lg),
          Wrap(
            spacing: NcSpace.sm,
            runSpacing: NcSpace.sm,
            children: [
              StatusPill(
                label: snapshot?.internetAvailable == true
                    ? '${strings.t('internet')}: ${strings.t('available')}'
                    : '${strings.t('internet')}: ${strings.t('unavailable')}',
                positive: snapshot?.internetAvailable == true,
              ),
              StatusPill(
                label: connectionLabel(strings, snapshot),
                positive:
                    snapshot?.connectionKinds.any(
                      (kind) => kind != ConnectionKind.none,
                    ) ==
                    true,
              ),
              StatusPill(
                label: snapshot?.tailscaleDetected == true
                    ? '${strings.t('tailscale')}: ${strings.t('detected')}'
                    : '${strings.t('tailscale')}: ${strings.t('notDetected')}',
                positive: snapshot?.tailscaleDetected == true,
              ),
            ],
          ),
          const SizedBox(height: NcSpace.lg),
          NcGrid(
            minWidth: 150,
            children: [
              NcStat(
                label: strings.t('localIp'),
                value: activeIp ?? '—',
                icon: Icons.computer_rounded,
              ),
              NcStat(
                label: strings.t('gateway'),
                value: snapshot?.gateway ?? '—',
                icon: Icons.router_rounded,
              ),
              NcStat(
                label: strings.t('dns'),
                value: snapshot?.dnsLatencyMs == null
                    ? '—'
                    : snapshot!.dnsLatencyMs!.toStringAsFixed(1),
                unit: snapshot?.dnsLatencyMs == null ? null : 'ms',
                tone: NcTone.latency(snapshot?.dnsLatencyMs),
                icon: Icons.dns_rounded,
              ),
              NcStat(
                label: strings.t('ipv6Addresses'),
                value: ipv6Addresses.isEmpty ? '—' : ipv6Addresses.join('\n'),
                icon: Icons.numbers_rounded,
              ),
              if (otherIpv4.isNotEmpty)
                NcStat(
                  label: strings.t('otherLocalIpv4Short'),
                  value: otherIpv4.join('\n'),
                  icon: Icons.lan_outlined,
                ),
              if (tailscaleAddresses.isNotEmpty)
                NcStat(
                  label: strings.t('tailscaleAddresses'),
                  value: tailscaleAddresses.join('\n'),
                  icon: Icons.vpn_lock_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _healthGradeLabel(AppStrings strings, SpeedTestResult result) {
  return switch (result.healthScore ?? -1) {
    >= 90 => strings.t('excellent'),
    >= 75 => strings.t('good'),
    >= 55 => strings.t('fair'),
    _ => strings.t('poor'),
  };
}

Color _healthColor(int score) => switch (score) {
  >= 90 => const Color(0xFF31D6C4),
  >= 75 => const Color(0xFF35A7FF),
  >= 55 => const Color(0xFFFFC857),
  _ => const Color(0xFFFF6B6B),
};

bool _isTailscaleAddress(String address) {
  final normalized = address.toLowerCase();
  if (normalized.startsWith('fd7a:115c:a1e0:')) return true;
  final parts = normalized.split('.');
  if (parts.length != 4 || parts.first != '100') return false;
  final second = int.tryParse(parts[1]);
  return second != null && second >= 64 && second <= 127;
}
