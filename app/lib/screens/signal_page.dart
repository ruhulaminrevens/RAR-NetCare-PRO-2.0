import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/network_labels.dart';
import '../core/router_advice.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/network_profile.dart';
import '../widgets/router_guide.dart';
import 'android_network_page.dart';
import 'section_scaffold.dart';

bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// The Signal tab: Wi-Fi link, mobile data and devices on Android, and this
/// computer's connection elsewhere.
class SignalPage extends StatelessWidget {
  const SignalPage({
    required this.strings,
    required this.snapshot,
    required this.onOpenSpeedTest,
    this.onRefreshNetwork,
    super.key,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final VoidCallback onOpenSpeedTest;
  final Future<void> Function()? onRefreshNetwork;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionHeaderBar(
        title: strings.t('navSignal'),
        subtitle: strings.t('signalSubtitle'),
        icon: Icons.network_wifi_rounded,
        accent: NcAccent.wifi,
      ),
      Expanded(
        child: _isAndroid
            ? AndroidNetworkPage(
                strings: strings,
                onOpenSpeedTest: onOpenSpeedTest,
                embedded: true,
                networkSnapshot: snapshot,
                onRefreshNetwork: onRefreshNetwork,
                sections: const [
                  AndroidNetworkSection.wifi,
                  AndroidNetworkSection.mobile,
                  AndroidNetworkSection.devices,
                ],
              )
            : _DesktopConnection(
                strings: strings,
                snapshot: snapshot,
                onRefreshNetwork: onRefreshNetwork,
              ),
      ),
    ],
  );
}

class _DesktopConnection extends StatelessWidget {
  const _DesktopConnection({
    required this.strings,
    required this.snapshot,
    this.onRefreshNetwork,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;
  final Future<void> Function()? onRefreshNetwork;

  @override
  Widget build(BuildContext context) {
    final snapshot = this.snapshot;
    final pad = NcSpace.page(MediaQuery.sizeOf(context).width);
    final dns = snapshot?.dnsLatencyMs;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, NcSpace.sm, pad, 120),
      children: [
        NcCard(
          accent: NcAccent.wifi.color,
          highlight: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t('connectionFacts'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: NcSpace.lg),
              NcGrid(
                children: [
                  NcStat(
                    label: strings.t('internetStatus'),
                    value: snapshot == null
                        ? '—'
                        : strings.t(
                            snapshot.internetAvailable ? 'online' : 'offline',
                          ),
                    tone: snapshot == null
                        ? NcTone.neutral
                        : snapshot.internetAvailable
                        ? NcTone.good
                        : NcTone.poor,
                    icon: Icons.public_rounded,
                  ),
                  NcStat(
                    label: strings.t('connection'),
                    value: snapshot == null
                        ? '—'
                        : connectionLabel(strings, snapshot),
                    icon: Icons.cable_rounded,
                  ),
                  NcStat(
                    label: strings.t('dns'),
                    value: dns == null ? '—' : dns.toStringAsFixed(0),
                    unit: dns == null ? null : 'ms',
                    tone: NcTone.latency(dns),
                    icon: Icons.dns_rounded,
                  ),
                  NcStat(
                    label: strings.t('localIp'),
                    value: snapshot?.activeLocalIp ?? '—',
                    icon: Icons.lan_rounded,
                  ),
                  NcStat(
                    label: strings.t('gateway'),
                    value: snapshot?.gateway ?? '—',
                    icon: Icons.router_rounded,
                  ),
                  NcStat(
                    label: strings.t('vpn'),
                    value:
                        snapshot?.hasVpn == true ||
                            snapshot?.tailscaleDetected == true
                        ? strings.t('connected')
                        : '—',
                    icon: Icons.vpn_lock_rounded,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: NcSpace.lg),
        NcCard(
          child: Row(
            children: [
              const NcIconBadge(
                icon: Icons.smartphone_rounded,
                accent: NcAccent.wifi,
                size: 36,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(child: Text(strings.t('desktopSignalNote'))),
            ],
          ),
        ),
        if (onRefreshNetwork != null && snapshot?.isMobile != true) ...[
          const SizedBox(height: NcSpace.lg),
          RouterGuideCard(
            strings: strings,
            gateway: snapshot?.gateway,
            routerName: snapshot?.routerName,
            tpLink: snapshot?.routerIsTpLink ?? false,
            facts: RouterFacts(
              onWifi: snapshot?.isWifi ?? false,
              hasIpv6: snapshot?.hasGlobalIpv6 ?? false,
              ipAccess: snapshot?.ipAccessType,
              ipStability: snapshot?.ipStability,
              dnsMs: snapshot?.dnsLatencyMs,
            ),
            onAnalyze: onRefreshNetwork!,
          ),
        ],
      ],
    );
  }
}
