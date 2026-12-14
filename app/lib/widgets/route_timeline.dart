import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/route_insights.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';

typedef Translate = String Function(String key);

/// A route trace drawn as a path from your device out to the destination.
/// Each hop is a node coloured by delay, with a bar for its reply time and a
/// tag for where it sits: your network, your carrier's shared address space
/// or the wider internet.
class RouteTimeline extends StatelessWidget {
  const RouteTimeline({
    required this.t,
    required this.hops,
    this.owners = const {},
    this.running = false,
    super.key,
  });

  final Translate t;
  final List<TraceHop> hops;
  final Map<String, IpOwner?> owners;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final slowest = hops
        .map((hop) => hop.ms ?? 0)
        .fold<double>(1, (a, b) => math.max(a, b));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Endpoint(
          icon: Icons.smartphone_rounded,
          label: t('thisDevice'),
          color: NcPalette.teal,
        ),
        for (var i = 0; i < hops.length; i++)
          _HopRow(
            t: t,
            hop: hops[i],
            owner: owners[hops[i].address],
            scale: slowest,
            last: i == hops.length - 1 && !running,
          ),
        if (running)
          Padding(
            padding: const EdgeInsets.only(left: 6, top: NcSpace.xs),
            child: Row(
              children: [
                const NcPulseDot(color: NcPalette.amber),
                const SizedBox(width: NcSpace.sm),
                Text(t('tracingNextHop')),
              ],
            ),
          ),
      ],
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.16),
          border: Border.all(color: color, width: 2),
        ),
        child: Icon(icon, size: 16, color: color),
      ),
      const SizedBox(width: NcSpace.md),
      Text(label, style: Theme.of(context).textTheme.titleSmall),
    ],
  );
}

class _HopRow extends StatelessWidget {
  const _HopRow({
    required this.t,
    required this.hop,
    required this.owner,
    required this.scale,
    required this.last,
  });

  final Translate t;
  final TraceHop hop;
  final IpOwner? owner;
  final double scale;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final zone = hopZone(hop.address);
    final tone = hop.ms == null
        ? NcTone.neutral
        : NcTone.latency(hop.ms, good: 40, fair: 120);
    final zoneColor = switch (zone) {
      HopZone.home => NcPalette.teal,
      HopZone.carrierNat => NcPalette.violet,
      HopZone.internet => NcPalette.azure,
      HopZone.silent => context.ncMuted,
    };
    final owner = this.owner;
    final detail = [
      if (owner?.organization case final organization?) organization,
      if (owner?.asn case final asn?) 'AS$asn',
      if (owner?.countryCode case final country?) country,
    ].join(' · ');
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(width: 2, height: 10, color: context.ncLine),
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tone.color.withValues(alpha: 0.18),
                    border: Border.all(color: tone.color, width: 2),
                  ),
                  child: Text(
                    '${hop.index}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : context.ncLine,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: NcSpace.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: NcSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          hop.address ?? t('noReply'),
                          maxLines: 1,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: hop.address == null ? context.ncMuted : null,
                          ),
                        ),
                      ),
                      if (hop.ms != null)
                        Text(
                          '${hop.ms! < 1 ? '<1' : hop.ms!.toStringAsFixed(hop.ms! < 10 ? 1 : 0)} ms',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: tone.color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: NcSpace.xs,
                    runSpacing: NcSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (zone != HopZone.silent)
                        NcTag(t(_zoneKey(zone)), color: zoneColor),
                      if (detail.isNotEmpty)
                        Text(detail, style: theme.textTheme.bodySmall),
                    ],
                  ),
                  if (hop.ms != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: const BorderRadius.all(NcRadius.pill),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: hop.ms! / scale),
                        duration:
                            MediaQuery.maybeDisableAnimationsOf(context) == true
                            ? Duration.zero
                            : NcMotion.medium,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value.clamp(0.02, 1.0),
                          minHeight: 4,
                          color: tone.color,
                          backgroundColor: context.ncLine,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _zoneKey(HopZone zone) => switch (zone) {
    HopZone.home => 'zoneHome',
    HopZone.carrierNat => 'zoneCarrierNat',
    HopZone.internet => 'zoneInternet',
    HopZone.silent => 'noReply',
  };
}
