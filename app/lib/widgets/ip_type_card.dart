import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/isp_report.dart';
import '../core/network_labels.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/ip_intelligence.dart';
import '../models/network_profile.dart';
import '../models/speed_test_result.dart';

/// Shows whether the line has its own public IP or one shared with other
/// customers, whether that IP changes, and how steady the speed has been.
class IpTypeCard extends StatelessWidget {
  const IpTypeCard({
    required this.strings,
    required this.snapshot,
    required this.results,
    this.onSaveWan,
    super.key,
  });

  final AppStrings strings;
  final NetworkSnapshot? snapshot;

  /// Saved tests on the current provider.
  final List<SpeedTestResult> results;

  /// Saves a router WAN IP the user typed (empty clears it) and checks again.
  final Future<void> Function(String wan)? onSaveWan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snapshot = this.snapshot;
    final verdict = ipVerdict(snapshot);
    final color = switch (verdict) {
      IpVerdict.dedicated => NcPalette.good,
      IpVerdict.publicDynamic || IpVerdict.publicNew => NcPalette.teal,
      IpVerdict.shared || IpVerdict.mobile => NcPalette.amber,
      IpVerdict.unknown => NcPalette.idle,
    };
    final icon = switch (verdict) {
      IpVerdict.dedicated => Icons.verified_rounded,
      IpVerdict.publicDynamic || IpVerdict.publicNew => Icons.public_rounded,
      IpVerdict.shared || IpVerdict.mobile => Icons.groups_rounded,
      IpVerdict.unknown => Icons.help_outline_rounded,
    };
    final publicIp = snapshot?.publicInfo?.ip;
    final wan = snapshot?.routerWanIp?.trim();
    final hasWan = wan != null && wan.isNotEmpty;
    final stability = ipStabilityShort(strings, snapshot);
    final steady = results.length < 3
        ? null
        : IspSummary.of(results).steadyShare;
    String fill(String key, Map<String, String> values) => values.entries.fold(
      strings.t(key),
      (text, entry) => text.replaceAll('{${entry.key}}', entry.value),
    );

    return NcCard(
      accent: color,
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: color.withValues(alpha: .16),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.t('ipv_${verdict.name}'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(strings.t('ipv_${verdict.name}_body')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.lg),
          NcGrid(
            minWidth: 150,
            children: [
              NcStat(
                label: strings.t('publicIp'),
                value: publicIp ?? '—',
                icon: Icons.language_rounded,
              ),
              NcStat(
                label: strings.t('ipRouterWan'),
                value: hasWan ? wan : strings.t('ipNotReported'),
                caption: hasWan
                    ? strings.t(
                        snapshot!.routerWanFromRouter
                            ? 'ipFromRouter'
                            : 'ipFromYou',
                      )
                    : null,
                tone: !hasWan
                    ? NcTone.neutral
                    : wan == publicIp
                    ? NcTone.good
                    : NcTone.fair,
                icon: Icons.router_rounded,
              ),
              NcStat(
                label: strings.t('ipChanges'),
                value: stability.$1,
                caption: stability.$2,
                tone: snapshot?.ipStability == IpStability.dynamicDetected
                    ? NcTone.fair
                    : NcTone.neutral,
                icon: Icons.history_toggle_off_rounded,
              ),
              NcStat(
                label: strings.t('ipSpeedSteady'),
                value: steady == null
                    ? strings.t('ipSteadyNone')
                    : fill('ipSteadyValue', {
                        'p': (steady * 100).round().toString(),
                      }),
                tone: steady == null
                    ? NcTone.neutral
                    : steady >= .8
                    ? NcTone.good
                    : steady >= .6
                    ? NcTone.fair
                    : NcTone.poor,
                icon: Icons.ssid_chart_rounded,
              ),
            ],
          ),
          if (snapshot?.routerName != null) ...[
            const SizedBox(height: NcSpace.sm),
            Text(
              fill('ipRouterSeen', {'name': snapshot!.routerName!}),
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.ncMuted,
              ),
            ),
          ],
          if (verdict == IpVerdict.unknown && publicIp != null) ...[
            const SizedBox(height: NcSpace.md),
            Text(
              fill('ipUnknownSteps', {
                'gateway': snapshot?.gateway ?? '192.168.0.1',
                'public': publicIp,
              }),
            ),
          ],
          if (onSaveWan != null &&
              publicIp != null &&
              (verdict == IpVerdict.unknown ||
                  (hasWan && !snapshot!.routerWanFromRouter))) ...[
            const SizedBox(height: NcSpace.md),
            _WanEntry(
              strings: strings,
              initial: hasWan && !snapshot!.routerWanFromRouter ? wan : '',
              onSave: onSaveWan!,
            ),
          ],
          const SizedBox(height: NcSpace.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: context.ncMuted,
              ),
              const SizedBox(width: NcSpace.sm),
              Expanded(
                child: Text(
                  strings.t('ipBandwidthNote'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.ncMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final _ipv4 = RegExp(
  r'^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$',
);

/// A box for the WAN IP shown on the router's own status page.
class _WanEntry extends StatefulWidget {
  const _WanEntry({
    required this.strings,
    required this.initial,
    required this.onSave,
  });

  final AppStrings strings;
  final String initial;
  final Future<void> Function(String wan) onSave;

  @override
  State<_WanEntry> createState() => _WanEntryState();
}

class _WanEntryState extends State<_WanEntry> {
  late final _controller = TextEditingController(text: widget.initial);
  bool _busy = false;
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.isNotEmpty && !_ipv4.hasMatch(text)) {
      setState(() => _invalid = true);
      return;
    }
    setState(() {
      _invalid = false;
      _busy = true;
    });
    try {
      await widget.onSave(text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              isDense: true,
              labelText: strings.t('routerWanIp'),
              hintText: '103.x.x.x',
              errorText: _invalid ? strings.t('ipWanInvalid') : null,
              prefixIcon: const Icon(Icons.router_outlined),
            ),
          ),
        ),
        const SizedBox(width: NcSpace.sm),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: FilledButton(
            onPressed: _busy ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(strings.t('ipWanCheck')),
          ),
        ),
      ],
    );
  }
}
