import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../services/wifi_safety_service.dart';
import 'section_scaffold.dart';

/// Official, free download pages. Each is the maker's own page.
abstract final class SafetyLinks {
  static final warpAndroid = Uri.parse(
    'https://play.google.com/store/apps/details?id=com.cloudflare.onedotonedotonedotone',
  );
  static final warpWindows = Uri.parse(
    'https://developers.cloudflare.com/warp-client/get-started/windows/',
  );
  static final avastAndroid = Uri.parse(
    'https://play.google.com/store/apps/details?id=com.avast.android.mobilesecurity',
  );
  static final avgAndroid = Uri.parse(
    'https://play.google.com/store/apps/details?id=com.antivirus',
  );
  static final avastWindows = Uri.parse('https://www.avast.com/windows');
  static final windowsSecurity = Uri.parse('windowsdefender:');
  static final windowsWifi = Uri.parse('ms-settings:network-wifi');
  static const dnsHost = 'one.one.one.one';
}

/// Public Wi-Fi safety: how safe the current connection is, what to turn on
/// to protect it (all free) and how to use public Wi-Fi safely.
class WifiSafetyPage extends StatefulWidget {
  const WifiSafetyPage({
    required this.strings,
    this.service,
    this.platform,
    this.openLink,
    this.openSetting,
    super.key,
  });

  final AppStrings strings;

  /// For tests; the page makes its own otherwise.
  final WifiSafetyService? service;

  /// For tests and screenshots: 'android' or 'windows'.
  final String? platform;
  final Future<bool> Function(Uri uri)? openLink;

  /// Opens an Android settings screen by its channel method name.
  final Future<bool> Function(String method)? openSetting;

  @override
  State<WifiSafetyPage> createState() => _WifiSafetyPageState();
}

class _WifiSafetyPageState extends State<WifiSafetyPage> {
  late final _service = widget.service ?? WifiSafetyService();
  WifiSafetyReport? _report;
  bool _checking = false;

  AppStrings get strings => widget.strings;

  bool get _android =>
      (widget.platform ??
          (kIsWeb
              ? ''
              : defaultTargetPlatform == TargetPlatform.android
              ? 'android'
              : '')) ==
      'android';

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final report = await _service.check();
    if (!mounted) return;
    setState(() {
      _report = report;
      _checking = false;
    });
  }

  Future<void> _open(Uri uri) async {
    final open =
        widget.openLink ??
        (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
    var opened = false;
    try {
      opened = await open(uri);
    } catch (_) {}
    if (!opened && mounted) _toast(strings.t('safetyLinkFailed'));
  }

  Future<void> _setting(String method, Uri windows) async {
    if (!_android) return _open(windows);
    final open =
        widget.openSetting ??
        (method) async =>
            await const MethodChannel('netcare/android_diagnostics')
                .invokeMethod<bool>(method) ==
            true;
    var opened = false;
    try {
      opened = await open(method);
    } catch (_) {}
    if (!opened && mounted) _toast(strings.t('safetyLinkFailed'));
  }

  void _toast(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copyHost() async {
    await Clipboard.setData(const ClipboardData(text: SafetyLinks.dnsHost));
    if (mounted) _toast(strings.t('copiedDnsHost'));
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final checks = report == null || _checking
        ? null
        : _ChecksCard(strings: strings, report: report, android: _android);
    final protect = _ProtectCard(
      strings: strings,
      android: _android,
      onOpen: _open,
      onSetting: _setting,
      onCopyHost: _copyHost,
    );
    final tips = _TipsCard(strings: strings);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeaderBar(
          title: strings.t('navSafety'),
          subtitle: strings.t('safetySubtitle'),
          icon: Icons.shield_rounded,
          accent: NcAccent.safety,
          trailing: IconButton(
            tooltip: strings.t('safetyRecheck'),
            onPressed: _checking ? null : _check,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final verdict = _VerdictCard(
                strings: strings,
                report: _checking ? null : report,
                onRecheck: _checking ? null : _check,
              );
              if (!wide) {
                return ListView(
                  padding: ncPagePadding(context),
                  children: [
                    verdict,
                    const SizedBox(height: NcSpace.gap),
                    ?checks,
                    if (checks != null) const SizedBox(height: NcSpace.gap),
                    protect,
                    const SizedBox(height: NcSpace.gap),
                    tips,
                  ],
                );
              }
              return ListView(
                padding: ncPagePadding(context),
                children: [
                  verdict,
                  const SizedBox(height: NcSpace.gap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            ?checks,
                            if (checks != null)
                              const SizedBox(height: NcSpace.gap),
                            tips,
                          ],
                        ),
                      ),
                      const SizedBox(width: NcSpace.gap),
                      Expanded(child: protect),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

NcTone verdictTone(SafetyVerdict verdict) => switch (verdict) {
  SafetyVerdict.safe => NcTone.good,
  SafetyVerdict.caution => NcTone.fair,
  SafetyVerdict.risk => NcTone.poor,
  _ => NcTone.neutral,
};

String securityLabel(AppStrings strings, WifiSecurity security) =>
    strings.t(switch (security) {
      WifiSecurity.open => 'secOpen',
      WifiSecurity.owe => 'secOwe',
      WifiSecurity.wep => 'secWep',
      WifiSecurity.wpa => 'secWpa',
      WifiSecurity.wpa2 => 'secWpa2',
      WifiSecurity.wpa3 => 'secWpa3',
      WifiSecurity.enterprise => 'secEnterprise',
      WifiSecurity.unknown => 'stateUnknown',
    });

class _VerdictCard extends StatelessWidget {
  const _VerdictCard({
    required this.strings,
    required this.report,
    required this.onRecheck,
  });

  final AppStrings strings;
  final WifiSafetyReport? report;
  final VoidCallback? onRecheck;

  @override
  Widget build(BuildContext context) {
    final report = this.report;
    if (report == null) {
      return NcCard(
        accent: NcAccent.safety.color,
        child: NcEmptyState(
          message: strings.t('safetyChecking'),
          icon: Icons.shield_outlined,
          loading: true,
        ),
      );
    }
    final theme = Theme.of(context);
    final verdict = report.verdict;
    final tone = verdictTone(verdict);
    final color = tone == NcTone.neutral ? NcPalette.azure : tone.color;
    final (title, detail, icon) = switch (verdict) {
      SafetyVerdict.safe => (
        'verdictSafe',
        report.protected ? 'verdictSafeVpnDetail' : 'verdictSafeDetail',
        Icons.verified_user_rounded,
      ),
      SafetyVerdict.caution => (
        'verdictCaution',
        'verdictCautionDetail',
        Icons.shield_outlined,
      ),
      SafetyVerdict.risk => (
        'verdictRisk',
        'verdictRiskDetail',
        Icons.gpp_bad_rounded,
      ),
      SafetyVerdict.notWifi => (
        'verdictNotWifi',
        'verdictNotWifiDetail',
        Icons.signal_cellular_alt_rounded,
      ),
      SafetyVerdict.offline => (
        'safetyOffline',
        'verdictOfflineDetail',
        Icons.cloud_off_rounded,
      ),
    };
    final network = report.onWifi
        ? [
            report.ssid ?? strings.t('safetyWifiNoName'),
            if (report.security != WifiSecurity.unknown)
              securityLabel(strings, report.security),
            if (report.protected)
              strings.t(report.warp == true ? 'warpOn' : 'chkVpn'),
          ].join(' · ')
        : null;
    return NcCard(
      accent: color,
      highlight: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  color.withValues(alpha: .35),
                  color.withValues(alpha: .08),
                ],
              ),
              border: Border.all(color: color.withValues(alpha: .6), width: 2),
            ),
            child: Icon(icon, color: color, size: 34),
          ),
          const SizedBox(width: NcSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.t(title),
                  key: const ValueKey('safetyVerdict'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (network != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    network,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: NcSpace.xs),
                Text(
                  strings.t(detail),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.ncMuted,
                  ),
                ),
                const SizedBox(height: NcSpace.sm),
                NcActions(
                  children: [
                    OutlinedButton.icon(
                      onPressed: onRecheck,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(strings.t('safetyRecheck')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckData {
  const _CheckData(this.icon, this.label, this.value, this.tone, [this.note]);

  final IconData icon;
  final String label;
  final String value;
  final NcTone tone;
  final String? note;
}

class _ChecksCard extends StatelessWidget {
  const _ChecksCard({
    required this.strings,
    required this.report,
    required this.android,
  });

  final AppStrings strings;
  final WifiSafetyReport report;
  final bool android;

  List<_CheckData> get _rows {
    String t(String key) => strings.t(key);
    final security = report.security;
    final portal = report.captive == CheckState.problem;
    return [
      if (report.onWifi)
        _CheckData(
          Icons.lock_rounded,
          t('chkSecurity'),
          securityLabel(strings, security),
          switch (security) {
            WifiSecurity.open ||
            WifiSecurity.wep => report.protected ? NcTone.fair : NcTone.poor,
            WifiSecurity.wpa => NcTone.fair,
            WifiSecurity.unknown => NcTone.neutral,
            _ => NcTone.good,
          },
          security.exposed ? t('secOpenNote') : null,
        ),
      _CheckData(
        Icons.login_rounded,
        t('chkPortal'),
        switch (report.captive) {
          CheckState.ok => t('portalNone'),
          CheckState.problem => t('portalFound'),
          CheckState.unknown => t('stateUnknown'),
        },
        switch (report.captive) {
          CheckState.ok => NcTone.good,
          CheckState.problem => NcTone.fair,
          CheckState.unknown => NcTone.neutral,
        },
        portal ? t('portalNote') : null,
      ),
      _CheckData(
        Icons.dns_rounded,
        t('chkDns'),
        switch (report.dns) {
          CheckState.ok => t('dnsNormal'),
          CheckState.problem => t('dnsRewritten'),
          CheckState.unknown => t('stateUnknown'),
        },
        switch (report.dns) {
          CheckState.ok => NcTone.good,
          CheckState.problem =>
            report.protected || report.privateDns == true
                ? NcTone.fair
                : NcTone.poor,
          CheckState.unknown => NcTone.neutral,
        },
        report.dns == CheckState.problem ? t('dnsNote') : null,
      ),
      _CheckData(
        Icons.https_rounded,
        t('chkTls'),
        switch (report.tls) {
          CheckState.ok => t('tlsValid'),
          CheckState.problem => portal ? t('stateUnknown') : t('tlsFailed'),
          CheckState.unknown => t('stateUnknown'),
        },
        switch (report.tls) {
          CheckState.ok => NcTone.good,
          CheckState.problem => portal ? NcTone.neutral : NcTone.poor,
          CheckState.unknown => NcTone.neutral,
        },
        report.tls == CheckState.problem && !portal ? t('tlsNote') : null,
      ),
      _CheckData(
        Icons.vpn_lock_rounded,
        t('chkVpn'),
        report.warp == true
            ? t('warpOn')
            : report.vpn == true
            ? t('stateOn')
            : report.vpn == false || report.warp == false
            ? t('stateOff')
            : t('stateUnknown'),
        report.protected
            ? NcTone.good
            : report.onWifi && security.exposed
            ? NcTone.poor
            : NcTone.neutral,
      ),
      if (android)
        _CheckData(
          Icons.enhanced_encryption_rounded,
          t('chkPrivateDns'),
          switch (report.privateDns) {
            true => [t('stateOn'), ?report.privateDnsServer].join(' · '),
            false => t('stateOff'),
            null => t('stateUnknown'),
          },
          report.privateDns == true ? NcTone.good : NcTone.neutral,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return NcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcCardHeader(
            title: strings.t('chkHeader'),
            subtitle: strings.t('chkHeaderSub'),
            icon: Icons.fact_check_rounded,
            accent: NcAccent.safety,
          ),
          const SizedBox(height: NcSpace.sm),
          for (var i = 0; i < rows.length; i++)
            _CheckRow(data: rows[i], last: i == rows.length - 1),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.data, required this.last});

  final _CheckData data;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = data.tone.color;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: context.ncLine)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .14),
              borderRadius: const BorderRadius.all(NcRadius.sm),
              border: Border.all(color: color.withValues(alpha: .35)),
            ),
            child: Icon(data.icon, size: 18, color: color),
          ),
          const SizedBox(width: NcSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        data.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: NcSpace.sm),
                    Expanded(
                      child: Text(
                        data.value,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: data.tone == NcTone.neutral ? null : color,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                if (data.note != null) ...[
                  const SizedBox(height: 4),
                  Text(data.note!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProtectCard extends StatelessWidget {
  const _ProtectCard({
    required this.strings,
    required this.android,
    required this.onOpen,
    required this.onSetting,
    required this.onCopyHost,
  });

  final AppStrings strings;
  final bool android;
  final Future<void> Function(Uri uri) onOpen;
  final Future<void> Function(String method, Uri windows) onSetting;
  final VoidCallback onCopyHost;

  @override
  Widget build(BuildContext context) {
    String t(String key) => strings.t(key);
    return NcCard(
      accent: NcAccent.safety.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcCardHeader(
            title: t('protectTitle'),
            subtitle: t('protectSubtitle'),
            icon: Icons.health_and_safety_rounded,
            accent: NcAccent.safety,
          ),
          const SizedBox(height: NcSpace.md),
          _ProtectItem(
            icon: Icons.vpn_lock_rounded,
            accent: NcAccent.wifi,
            title: t('warpTitle'),
            body: t('warpBody'),
            actions: [
              FilledButton.icon(
                key: const ValueKey('safetyWarp'),
                onPressed: () => onOpen(
                  android ? SafetyLinks.warpAndroid : SafetyLinks.warpWindows,
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(t(android ? 'warpGetAndroid' : 'warpGetWindows')),
              ),
            ],
          ),
          _ProtectItem(
            icon: Icons.enhanced_encryption_rounded,
            accent: NcAccent.records,
            title: t('dnsTitle'),
            body: t(android ? 'dnsStepsAndroid' : 'dnsStepsWindows'),
            actions: [
              OutlinedButton.icon(
                onPressed: () =>
                    onSetting('openPrivateDns', SafetyLinks.windowsWifi),
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: Text(t('openSettingsButton')),
              ),
              if (android)
                TextButton.icon(
                  onPressed: onCopyHost,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(t('copyDnsHost')),
                ),
            ],
          ),
          _ProtectItem(
            icon: Icons.wifi_off_rounded,
            accent: NcAccent.tracker,
            title: t('autoTitle'),
            body: t('autoBody'),
            actions: [
              OutlinedButton.icon(
                onPressed: () =>
                    onSetting('openWifiList', SafetyLinks.windowsWifi),
                icon: const Icon(Icons.wifi_rounded, size: 18),
                label: Text(t('wifiSettingsButton')),
              ),
            ],
          ),
          _ProtectItem(
            icon: Icons.security_rounded,
            accent: NcAccent.isp,
            title: t('avTitle'),
            body: android
                ? t('avBody')
                : '${t('avWindowsBody')} ${t('avBody')}',
            last: true,
            actions: android
                ? [
                    OutlinedButton(
                      onPressed: () => onOpen(SafetyLinks.avastAndroid),
                      child: const Text('Avast Mobile Security'),
                    ),
                    OutlinedButton(
                      onPressed: () => onOpen(SafetyLinks.avgAndroid),
                      child: const Text('AVG AntiVirus Free'),
                    ),
                  ]
                : [
                    OutlinedButton.icon(
                      onPressed: () => onOpen(SafetyLinks.windowsSecurity),
                      icon: const Icon(Icons.shield_rounded, size: 18),
                      label: Text(t('avWindowsSecurity')),
                    ),
                    OutlinedButton(
                      onPressed: () => onOpen(SafetyLinks.avastWindows),
                      child: const Text('Avast Free Antivirus'),
                    ),
                  ],
          ),
        ],
      ),
    );
  }
}

class _ProtectItem extends StatelessWidget {
  const _ProtectItem({
    required this.icon,
    required this.accent,
    required this.title,
    required this.body,
    required this.actions,
    this.last = false,
  });

  final IconData icon;
  final NcAccent accent;
  final String title;
  final String body;
  final List<Widget> actions;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: EdgeInsets.only(bottom: last ? 0 : NcSpace.sm),
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.color.withValues(alpha: .12),
            accent.partner.withValues(alpha: .04),
          ],
        ),
        borderRadius: const BorderRadius.all(NcRadius.md),
        border: Border.all(color: accent.color.withValues(alpha: .3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NcIconBadge(icon: icon, accent: accent, size: NcIconSize.row),
          const SizedBox(width: NcSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(body, style: theme.textTheme.bodySmall),
                const SizedBox(height: NcSpace.sm),
                NcActions(children: actions),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TipsCard extends StatelessWidget {
  const _TipsCard({required this.strings});

  final AppStrings strings;

  static const _tips = [
    (Icons.vpn_lock_rounded, 'tipVpn'),
    (Icons.wifi_off_rounded, 'tipAuto'),
    (Icons.folder_off_rounded, 'tipSharing'),
    (Icons.account_balance_rounded, 'tipBanking'),
    (Icons.logout_rounded, 'tipLogout'),
    (Icons.password_rounded, 'tip2fa'),
    (Icons.https_rounded, 'tipHttps'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcCardHeader(
            title: strings.t('tipsTitle'),
            icon: Icons.tips_and_updates_rounded,
            accent: NcAccent.tracker,
          ),
          const SizedBox(height: NcSpace.sm),
          for (final (icon, key) in _tips)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: NcAccent.safety.color),
                  const SizedBox(width: NcSpace.sm),
                  Expanded(
                    child: Text(
                      strings.t(key),
                      style: theme.textTheme.bodyMedium,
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
