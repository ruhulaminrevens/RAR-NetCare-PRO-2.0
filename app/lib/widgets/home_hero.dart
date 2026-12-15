import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/home_health.dart';
import '../core/network_labels.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/ip_intelligence.dart';
import '../models/network_profile.dart';
import '../services/latency_probe.dart';

/// A shortcut from Home to one of the other sections.
class HomeShortcut {
  const HomeShortcut({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onTap,
    this.caption,
  });

  final String label;

  /// A short live detail under the label, such as the ping or the ISP.
  final String? caption;
  final IconData icon;
  final NcAccent accent;
  final VoidCallback onTap;
}

/// The top of the Home tab: whether the internet is up, a live health score,
/// live ping, jitter and loss, the path from the provider to this device,
/// what is worth knowing about the connection, and shortcuts to the other
/// sections.
class HomeHero extends StatefulWidget {
  const HomeHero({
    required this.strings,
    required this.snapshot,
    required this.loading,
    required this.onRefresh,
    this.shortcuts = const [],
    this.active = true,
    this.probe,
    this.onOpenLatency,
    super.key,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final bool loading;
  final Future<void> Function() onRefresh;
  final List<HomeShortcut> shortcuts;

  /// Live probes run only while Home is the visible tab.
  final bool active;

  /// For tests; Home makes its own otherwise.
  final LatencyProbe? probe;
  final VoidCallback? onOpenLatency;

  @override
  State<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<HomeHero> with WidgetsBindingObserver {
  static const _every = Duration(seconds: 2);
  late final LatencyProbe _probe = widget.probe ?? LatencyProbe();
  Timer? _timer;
  bool _foreground = true;
  String? _route;

  AppStrings get strings => widget.strings;
  bool get _online => widget.snapshot?.internetAvailable == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _route = _routeOf(widget.snapshot);
    _sync();
  }

  @override
  void didUpdateWidget(HomeHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    final route = _routeOf(widget.snapshot);
    if (route != _route) {
      _route = route;
      _probe.reset();
    }
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  static String? _routeOf(NetworkSnapshot? snapshot) => snapshot == null
      ? null
      : '${snapshot.connectionKinds.map((k) => k.name).join('+')}|'
            '${snapshot.activeLocalIp ?? snapshot.wifiIp}';

  void _sync() {
    final run = widget.active && _foreground && _online;
    if (run && _timer == null) {
      _timer = Timer.periodic(_every, (_) => _tick());
      unawaited(_tick());
    } else if (!run && _timer != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> _tick() async {
    await _probe.probe();
    if (mounted) setState(() {});
  }

  double? get _gatewayMs {
    for (final check in widget.snapshot?.checks ?? const <EndpointCheck>[]) {
      if (check.label.toLowerCase().startsWith('gateway')) {
        return check.reachable ? check.latencyMs : null;
      }
    }
    return null;
  }

  EndpointCheck? get _gatewayCheck {
    for (final check in widget.snapshot?.checks ?? const <EndpointCheck>[]) {
      if (check.label.toLowerCase().startsWith('gateway')) return check;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    final health = homeHealth(
      online: snapshot?.internetAvailable,
      gatewayMs: _gatewayMs,
      dnsMs: snapshot?.dnsLatencyMs,
      pingMs: _probe.ping,
      jitterMs: _probe.jitter,
      lossPercent: _probe.loss,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NcCard(
          accent: NcAccent.home.color,
          highlight: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              final ring = _HealthRing(
                strings: strings,
                health: health,
                size: wide ? 168 : 96,
              );
              final status = _status(context);
              final path = _path(context);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              status,
                              const SizedBox(height: NcSpace.lg),
                              path,
                            ],
                          ),
                        ),
                        const SizedBox(width: NcSpace.lg * 2),
                        ring,
                      ],
                    )
                  else ...[
                    status,
                    const SizedBox(height: NcSpace.md),
                    Row(
                      children: [
                        ring,
                        const SizedBox(width: NcSpace.md),
                        Expanded(
                          child: _HealthLine(strings: strings, health: health),
                        ),
                      ],
                    ),
                    const SizedBox(height: NcSpace.md),
                    path,
                  ],
                  if (wide) ...[
                    const SizedBox(height: NcSpace.lg),
                    _HealthLine(strings: strings, health: health),
                  ],
                  const SizedBox(height: NcSpace.md),
                  _liveMetrics(),
                ],
              );
            },
          ),
        ),
        if (_insights.isNotEmpty) ...[
          NcSectionLabel(
            strings.t('homeInsights'),
            trailing: Text(
              strings.t('homeTapHint'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.ncMuted),
            ),
          ),
          Wrap(
            spacing: NcSpace.sm,
            runSpacing: NcSpace.sm,
            children: [
              for (final insight in _insights)
                _InsightChip(insight: insight, strings: strings),
            ],
          ),
        ],
        if (widget.shortcuts.isNotEmpty) ...[
          NcSectionLabel(strings.t('jumpTo')),
          NcGrid(
            minWidth: 150,
            spacing: NcSpace.sm,
            children: [
              for (final shortcut in widget.shortcuts)
                _ShortcutTile(shortcut: shortcut),
            ],
          ),
        ],
      ],
    );
  }

  Widget _status(BuildContext context) {
    final theme = Theme.of(context);
    final snapshot = widget.snapshot;
    final online = _online;
    final statusColor = snapshot == null
        ? NcPalette.idle
        : online
        ? NcPalette.good
        : NcPalette.poor;
    final headline = snapshot == null
        ? strings.t('checkingNetwork')
        : strings.t(online ? 'homeOnline' : 'homeOffline');
    final provider = snapshot?.publicInfo?.providerName;
    final details = [
      if (snapshot != null) connectionLabel(strings, snapshot),
      ?provider,
    ].join(' · ');
    return Row(
      children: [
        NcPulseDot(
          color: statusColor,
          active: widget.loading || online,
          size: 11,
        ),
        const SizedBox(width: NcSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headline,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (details.isNotEmpty)
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.ncMuted,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: strings.t('refresh'),
          onPressed: widget.loading ? null : widget.onRefresh,
          icon: widget.loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  Widget _path(BuildContext context) {
    final snapshot = widget.snapshot;
    final provider = snapshot?.publicInfo?.providerName;
    final asn = snapshot?.publicInfo?.asn;
    final gatewayCheck = _gatewayCheck;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.t('yourPath'),
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: context.ncMuted),
        ),
        const SizedBox(height: NcSpace.md),
        NcPathStrip(
          live: _online,
          nodes: [
            NcPathNode(
              icon: Icons.public_rounded,
              title: strings.t('internetNode'),
              detail: asn == null ? provider : 'AS$asn',
              metric: _ms(snapshot?.dnsLatencyMs, strings.t('dns')),
              tone: NcTone.latency(snapshot?.dnsLatencyMs),
            ),
            NcPathNode(
              icon: Icons.router_rounded,
              title: strings.t('routerNode'),
              detail: snapshot?.gateway,
              metric: gatewayCheck == null
                  ? null
                  : gatewayCheck.reachable
                  ? _ms(gatewayCheck.latencyMs, null)
                  : strings.t('blocked'),
              tone: gatewayCheck == null
                  ? NcTone.neutral
                  : gatewayCheck.reachable
                  ? NcTone.latency(gatewayCheck.latencyMs, good: 10, fair: 40)
                  : NcTone.poor,
            ),
            NcPathNode(
              icon: snapshot?.isMobile == true
                  ? Icons.smartphone_rounded
                  : Icons.devices_rounded,
              title: strings.t('thisDevice'),
              detail: snapshot?.activeLocalIp ?? snapshot?.wifiIp,
              metric: snapshot == null
                  ? null
                  : connectionLabel(strings, snapshot),
            ),
          ],
        ),
      ],
    );
  }

  Widget _liveMetrics() {
    final ping = _probe.ping;
    final jitter = _probe.jitter;
    final loss = _probe.loss;
    final gateway = _gatewayMs;
    final dns = widget.snapshot?.dnsLatencyMs;
    final measuring = strings.t('homeMeasuring');
    return NcGrid(
      minWidth: 150,
      spacing: NcSpace.sm,
      children: [
        _MetricTile(
          icon: Icons.network_ping_rounded,
          label: strings.t('trayPing'),
          value: ping == null ? measuring : pingText(ping),
          tone: NcTone.latency(ping),
          trend: _probe.results,
          onTap: widget.onOpenLatency,
        ),
        _MetricTile(
          icon: Icons.ssid_chart_rounded,
          label: strings.t('jitter'),
          value: jitter == null ? measuring : _ms(jitter, null)!,
          tone: NcTone.latency(jitter, good: 10, fair: 30),
          onTap: widget.onOpenLatency,
        ),
        _MetricTile(
          icon: Icons.sync_problem_rounded,
          label: strings.t('trayLoss'),
          value: loss == null ? measuring : lossText(loss),
          tone: loss == null
              ? NcTone.neutral
              : loss <= 0
              ? NcTone.good
              : loss < 10
              ? NcTone.fair
              : NcTone.poor,
          onTap: widget.onOpenLatency,
        ),
        _MetricTile(
          icon: Icons.router_rounded,
          label: strings.t('routerNode'),
          value: gateway == null ? '–' : _ms(gateway, null)!,
          tone: NcTone.latency(gateway, good: 10, fair: 40),
          onTap: widget.onOpenLatency,
        ),
        _MetricTile(
          icon: Icons.dns_rounded,
          label: strings.t('dns'),
          value: dns == null ? '–' : _ms(dns, null)!,
          tone: NcTone.latency(dns),
          onTap: widget.onOpenLatency,
        ),
      ],
    );
  }

  List<_Insight> get _insights {
    final snapshot = widget.snapshot;
    if (snapshot == null) return const [];
    final type = snapshot.ipAccessType;
    return [
      if (type == IpAccessType.cgnatConfirmed ||
          type == IpAccessType.sharedLikely)
        const _Insight(
          Icons.groups_rounded,
          'insightCgnatTitle',
          'insightCgnatBody',
          NcPalette.amber,
        )
      else if (type == IpAccessType.directPublic ||
          type == IpAccessType.publicAtRouter)
        const _Insight(
          Icons.public_rounded,
          'insightPublicTitle',
          'insightPublicBody',
          NcPalette.teal,
        ),
      if (snapshot.tailscaleDetected)
        const _Insight(
          Icons.hub_rounded,
          'insightTailscaleTitle',
          'insightTailscaleBody',
          NcPalette.violet,
        ),
      if (snapshot.hasVpn)
        const _Insight(
          Icons.vpn_lock_rounded,
          'insightVpnTitle',
          'insightVpnBody',
          NcPalette.amber,
        ),
      if (snapshot.isMobile)
        const _Insight(
          Icons.signal_cellular_alt_rounded,
          'insightMobileTitle',
          'insightMobileBody',
          NcPalette.azure,
        ),
      if (snapshot.hasGlobalIpv6)
        const _Insight(
          Icons.looks_6_rounded,
          'insightIpv6Title',
          'insightIpv6Body',
          NcPalette.good,
        )
      else
        const _Insight(
          Icons.looks_6_outlined,
          'insightNoIpv6Title',
          'insightNoIpv6Body',
          NcPalette.idle,
        ),
    ];
  }

  static String? _ms(double? value, String? prefix) {
    if (value == null) return null;
    final text = '${value.toStringAsFixed(value < 10 ? 1 : 0)} ms';
    return prefix == null ? text : '$prefix $text';
  }
}

/// The health score as a glowing ring that fills to the score.
class _HealthRing extends StatelessWidget {
  const _HealthRing({
    required this.strings,
    required this.health,
    required this.size,
  });

  final AppStrings strings;
  final HomeHealth? health;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final health = this.health;
    final color = health?.tone.color ?? NcPalette.idle;
    return Semantics(
      label: health == null
          ? strings.t('homeHealthTitle')
          : '${strings.t('homeHealthTitle')} ${health.score}/100',
      child: Tooltip(
        message: strings.t('homeScoreHint'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: size,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (health?.score ?? 0) / 100),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => CustomPaint(
                  painter: _RingPainter(
                    value: value,
                    color: color,
                    track: context.ncLine,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          health == null ? '–' : '${(value * 100).round()}',
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: color,
                            fontSize: size * .24,
                          ),
                        ),
                        Text(
                          health == null
                              ? strings.t('homeMeasuring')
                              : strings.t(health.gradeKey),
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: NcSpace.sm),
            Text(
              strings.t('homeHealthTitle'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: context.ncMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.track});

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * .085;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke);
    const start = math.pi * .75;
    const sweep = math.pi * 1.5;
    canvas.drawArc(
      arc,
      start,
      sweep,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
    if (value <= 0) return;
    final shader = SweepGradient(
      startAngle: start,
      endAngle: start + sweep,
      colors: [NcPalette.teal, NcPalette.azure, color],
    ).createShader(arc);
    // A soft glow under the filled arc.
    canvas.drawArc(
      arc,
      start,
      sweep * value,
      false,
      Paint()
        ..color = color.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawArc(
      arc,
      start,
      sweep * value,
      false,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// One plain sentence on the biggest problem, or that all is clear.
class _HealthLine extends StatelessWidget {
  const _HealthLine({required this.strings, required this.health});

  final AppStrings strings;
  final HomeHealth? health;

  @override
  Widget build(BuildContext context) {
    final health = this.health;
    final tone = health?.tone ?? NcTone.neutral;
    final key = switch (health?.issue) {
      null => 'homeMeasuring',
      HomeIssue.offline => 'homeIssueOffline',
      HomeIssue.loss => 'homeIssueLoss',
      HomeIssue.ping => 'homeIssuePing',
      HomeIssue.jitter => 'homeIssueJitter',
      HomeIssue.router => 'homeIssueRouter',
      HomeIssue.dns => 'homeIssueDns',
      HomeIssue.none => 'homeIssueNone',
    };
    final value = health?.value;
    final text = strings
        .t(key)
        .replaceAll(
          '{value}',
          value == null
              ? '–'
              : health?.issue == HomeIssue.loss
              ? lossText(value)
              : '${value.round()} ms',
        );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NcSpace.md,
        vertical: NcSpace.sm + 2,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: [
            tone.color.withValues(alpha: .16),
            tone.color.withValues(alpha: .04),
          ],
        ),
        border: Border.all(color: tone.color.withValues(alpha: .35)),
      ),
      child: Row(
        children: [
          Icon(
            health?.issue == HomeIssue.none
                ? Icons.verified_rounded
                : health == null
                ? Icons.hourglass_top_rounded
                : Icons.info_rounded,
            color: tone.color,
            size: 20,
          ),
          const SizedBox(width: NcSpace.sm),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.tone,
    this.trend,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final NcTone tone;
  final List<double?>? trend;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = this.trend;
    return NcPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(NcSpace.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: tone.color.withValues(alpha: context.ncDark ? .08 : .06),
          border: Border.all(color: tone.color.withValues(alpha: .3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: tone.color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                color: tone == NcTone.neutral ? null : tone.color,
              ),
            ),
            if (trend != null && trend.whereType<double>().length > 1) ...[
              const SizedBox(height: 4),
              NcSparkline(
                values: trend,
                color: tone.color,
                height: 22,
                invert: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Insight {
  const _Insight(this.icon, this.titleKey, this.bodyKey, this.color);

  final IconData icon;
  final String titleKey;
  final String bodyKey;
  final Color color;
}

class _InsightChip extends StatelessWidget {
  const _InsightChip({required this.insight, required this.strings});

  final _Insight insight;
  final AppStrings strings;

  void _open(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(insight.icon, color: insight.color),
                const SizedBox(width: NcSpace.sm),
                Expanded(
                  child: Text(
                    strings.t(insight.titleKey),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: NcSpace.md),
            Text(
              strings.t(insight.bodyKey),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: NcSpace.lg),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(strings.t('close')),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => NcPressable(
    onTap: () => _open(context),
    child: Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        color: insight.color.withValues(alpha: context.ncDark ? .14 : .10),
        borderRadius: const BorderRadius.all(NcRadius.pill),
        border: Border.all(color: insight.color.withValues(alpha: .4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(insight.icon, size: 18, color: insight.color),
          const SizedBox(width: 6),
          Text(
            strings.t(insight.titleKey),
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 4),
          Icon(Icons.info_outline_rounded, size: 14, color: context.ncMuted),
        ],
      ),
    ),
  );
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.shortcut});

  final HomeShortcut shortcut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = shortcut.accent.color;
    return NcPressable(
      onTap: shortcut.onTap,
      child: Container(
        padding: const EdgeInsets.all(NcSpace.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: context.ncDark ? .20 : .12),
              color.withValues(alpha: .03),
            ],
          ),
          border: Border.all(color: color.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            NcIconBadge(icon: shortcut.icon, accent: shortcut.accent, size: 38),
            const SizedBox(width: NcSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shortcut.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (shortcut.caption != null)
                    Text(
                      shortcut.caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.ncMuted,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_rounded, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}
