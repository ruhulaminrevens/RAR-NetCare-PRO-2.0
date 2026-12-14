import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_strings.dart';
import '../core/router_advice.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/ip_intelligence.dart';

/// The router's admin page, only for a private gateway address.
Uri? routerAdminUrl(String? gateway) {
  final host = gateway?.trim();
  if (host == null || !isPrivateIpv4(host)) return null;
  return Uri(scheme: 'http', host: host, path: '/');
}

Color routerTipColor(RouterTipLevel level) => switch (level) {
  RouterTipLevel.fix => NcPalette.poor,
  RouterTipLevel.improve => NcPalette.azure,
  RouterTipLevel.check => NcPalette.amber,
  RouterTipLevel.good => NcPalette.good,
};

String routerTipText(
  AppStrings strings,
  String key,
  Map<String, String> values,
) {
  return values.entries.fold(
    strings.t(key),
    (text, entry) => text.replaceAll('{${entry.key}}', entry.value),
  );
}

/// Router optimisation: one button checks the connection, then the card lists
/// what to change in the router's admin page and the exact values to use.
class RouterGuideCard extends StatefulWidget {
  const RouterGuideCard({
    required this.strings,
    required this.facts,
    required this.onAnalyze,
    this.gateway,
    this.routerName,
    this.tpLink = false,
    this.openUrl,
    super.key,
  });

  final AppStrings strings;
  final RouterFacts facts;
  final Future<void> Function() onAnalyze;
  final String? gateway;
  final String? routerName;
  final bool tpLink;
  final Future<bool> Function(Uri uri)? openUrl;

  @override
  State<RouterGuideCard> createState() => _RouterGuideCardState();
}

class _RouterGuideCardState extends State<RouterGuideCard> {
  bool _busy = false;
  bool _planned = false;

  AppStrings get strings => widget.strings;

  Future<void> _optimize() async {
    setState(() => _busy = true);
    try {
      await widget.onAnalyze();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _planned = true;
        });
      }
    }
  }

  Future<void> _openAdmin(Uri url) async {
    final open =
        widget.openUrl ??
        (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
    await open(url);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final admin = routerAdminUrl(widget.gateway);
    final tips = routerTips(widget.facts);
    final router = widget.routerName;
    return NcCard(
      accent: NcAccent.wifi.color,
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const NcIconBadge(
                icon: Icons.router_rounded,
                accent: NcAccent.wifi,
                size: 48,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      router ?? strings.t('routerGuideTitle'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (widget.gateway != null)
                      Text(
                        widget.gateway!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.md),
          Text(strings.t('routerGuideIntro')),
          const SizedBox(height: NcSpace.md),
          Wrap(
            spacing: NcSpace.sm,
            runSpacing: NcSpace.sm,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _optimize,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high_rounded),
                label: Text(
                  strings.t(_busy ? 'routerOptimizing' : 'routerOptimize'),
                ),
              ),
              if (admin != null)
                OutlinedButton.icon(
                  onPressed: () => _openAdmin(admin),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(strings.t('routerOpenAdmin')),
                ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          Text(
            admin == null
                ? strings.t('routerNoGateway')
                : routerTipText(strings, 'routerAdminHint', {
                    'url': widget.tpLink
                        ? '${admin.host} / tplinkwifi.net'
                        : admin.host,
                  }),
            style: theme.textTheme.bodySmall?.copyWith(color: context.ncMuted),
          ),
          if (_planned) ...[
            const SizedBox(height: NcSpace.lg),
            Text(
              routerTipText(strings, 'routerPlanReady', {
                'n':
                    '${tips.where((tip) => tip.level != RouterTipLevel.good).length}',
              }),
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: NcSpace.sm),
            for (final tip in tips)
              _TipTile(strings: strings, tip: tip, tpLink: widget.tpLink),
            const SizedBox(height: NcSpace.sm),
            _Note(
              icon: Icons.save_alt_rounded,
              text: strings.t('routerBackupNote'),
            ),
          ],
          const SizedBox(height: NcSpace.sm),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              // Its own storage key, so it never reads the scroll offset that
              // a surrounding list keeps under the same storage slot.
              key: const PageStorageKey('routerLearn'),
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              expandedAlignment: Alignment.centerLeft,
              childrenPadding: const EdgeInsets.only(bottom: NcSpace.sm),
              leading: const Icon(Icons.school_rounded),
              title: Text(strings.t('routerLearnTitle')),
              children: [
                for (final key in const [
                  'routerLearnIpv4',
                  'routerLearnIpv6',
                  'routerLearnWan',
                  'routerLearnBands',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: NcSpace.sm),
                    child: Text(strings.t(key)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TipTile extends StatelessWidget {
  const _TipTile({
    required this.strings,
    required this.tip,
    required this.tpLink,
  });

  final AppStrings strings;
  final RouterTip tip;
  final bool tpLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = routerTipColor(tip.level);
    final level = switch (tip.level) {
      RouterTipLevel.fix => 'routerLevelFix',
      RouterTipLevel.improve => 'routerLevelImprove',
      RouterTipLevel.check => 'routerLevelCheck',
      RouterTipLevel.good => 'routerLevelGood',
    };
    final whereKey =
        tpLink && strings.t('rt_${tip.id}_where_tp') != 'rt_${tip.id}_where_tp'
        ? 'rt_${tip.id}_where_tp'
        : 'rt_${tip.id}_where';
    final setting = tip.setting;
    return Container(
      margin: const EdgeInsets.only(bottom: NcSpace.sm),
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: .45)),
        color: color.withValues(alpha: .07),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  routerTipText(strings, 'rt_${tip.id}_title', tip.values),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: NcSpace.sm),
              NcTag(strings.t(level), color: color),
            ],
          ),
          const SizedBox(height: 4),
          Text(routerTipText(strings, 'rt_${tip.id}_body', tip.values)),
          if (tip.hasWhere) ...[
            const SizedBox(height: 6),
            Text(
              '${strings.t('routerWhere')}: ${strings.t(whereKey)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.ncMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (setting != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: color.withValues(alpha: .14),
                    ),
                    child: Text(
                      '${strings.t('routerSetTo')}: $setting',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: strings.t('routerCopy'),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: setting));
                    if (!context.mounted) return;
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(content: Text(strings.t('routerCopied'))),
                    );
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: context.ncMuted),
      const SizedBox(width: NcSpace.sm),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: context.ncMuted),
        ),
      ),
    ],
  );
}
