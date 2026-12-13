import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/network_labels.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/network_profile.dart';

/// A shortcut from Home to one of the other sections.
class HomeShortcut {
  const HomeShortcut({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final NcAccent accent;
  final VoidCallback onTap;
}

/// The top of the Home tab: whether the internet is up, the path from the
/// provider to this device, and shortcuts to the other sections.
class HomeHero extends StatelessWidget {
  const HomeHero({
    required this.strings,
    required this.snapshot,
    required this.loading,
    required this.onRefresh,
    this.shortcuts = const [],
    super.key,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final bool loading;
  final Future<void> Function() onRefresh;
  final List<HomeShortcut> shortcuts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snapshot = this.snapshot;
    final online = snapshot?.internetAvailable == true;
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

    EndpointCheck? gatewayCheck;
    for (final check in snapshot?.checks ?? const <EndpointCheck>[]) {
      if (check.label.toLowerCase().startsWith('gateway')) {
        gatewayCheck = check;
        break;
      }
    }
    final asn = snapshot?.publicInfo?.asn;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NcCard(
          accent: NcAccent.home.color,
          highlight: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  NcPulseDot(
                    color: statusColor,
                    active: loading || online,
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
                    onPressed: loading ? null : onRefresh,
                    icon: loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: NcSpace.lg),
              Text(
                strings.t('yourPath'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.ncMuted,
                ),
              ),
              const SizedBox(height: NcSpace.md),
              NcPathStrip(
                live: online,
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
                        ? NcTone.latency(
                            gatewayCheck.latencyMs,
                            good: 10,
                            fair: 40,
                          )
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
          ),
        ),
        if (shortcuts.isNotEmpty) ...[
          NcSectionLabel(strings.t('jumpTo')),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final shortcut in shortcuts)
                  Padding(
                    padding: const EdgeInsets.only(right: NcSpace.sm),
                    child: _ShortcutPill(shortcut: shortcut),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String? _ms(double? value, String? prefix) {
    if (value == null) return null;
    final text = '${value.toStringAsFixed(value < 10 ? 1 : 0)} ms';
    return prefix == null ? text : '$prefix $text';
  }
}

class _ShortcutPill extends StatelessWidget {
  const _ShortcutPill({required this.shortcut});

  final HomeShortcut shortcut;

  @override
  Widget build(BuildContext context) => NcPressable(
    onTap: shortcut.onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
      decoration: BoxDecoration(
        color: shortcut.accent.color.withValues(
          alpha: context.ncDark ? .14 : .10,
        ),
        borderRadius: const BorderRadius.all(NcRadius.pill),
        border: Border.all(color: shortcut.accent.color.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NcIconBadge(icon: shortcut.icon, accent: shortcut.accent, size: 30),
          const SizedBox(width: NcSpace.sm),
          Text(
            shortcut.label,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );
}
