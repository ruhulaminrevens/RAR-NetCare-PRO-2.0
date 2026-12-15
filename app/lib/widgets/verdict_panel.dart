import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/latency_verdict.dart';
import '../design/nc_tokens.dart';

String _ms(double? ms) => ms == null ? '–' : '${ms.round()} ms';

String _size(double mb) =>
    mb >= 1024 ? '${(mb / 1024).toStringAsFixed(1)} GB' : '${mb.round()} MB';

/// One plain sentence for a finding, in the app's language.
String verdictText(AppStrings strings, VerdictFinding finding) {
  final key = switch (finding.kind) {
    VerdictKind.waiting => 'verdictWaiting',
    VerdictKind.offline => 'verdictOffline',
    VerdictKind.localLink => 'verdictLocalLink',
    VerdictKind.slowMobile => 'verdictSlowMobile',
    VerdictKind.slowLine => 'verdictSlowLine',
    VerdictKind.routeSlow =>
      finding.ms == null ? 'verdictRouteSlowNoRef' : 'verdictRouteSlow',
    VerdictKind.dnsSlow => 'verdictDnsSlow',
    VerdictKind.lowMemory => 'verdictLowMemory',
    VerdictKind.lowStorage => 'verdictLowStorage',
    VerdictKind.allGood => 'verdictAllGood',
  };
  final and = strings.t('andJoin');
  final names = finding.names.length < 2
      ? finding.names.join()
      : '${finding.names.sublist(0, finding.names.length - 1).join(', ')} '
            '$and ${finding.names.last}';
  return strings
      .t(key)
      .replaceAll('{ms}', _ms(finding.ms))
      .replaceAll('{size}', _size(finding.ms ?? 0))
      .replaceAll('{names}', names);
}

class VerdictPanel extends StatelessWidget {
  const VerdictPanel({
    required this.strings,
    required this.findings,
    super.key,
  });

  final AppStrings strings;
  final List<VerdictFinding> findings;

  IconData _icon(VerdictFinding finding) => switch (finding.kind) {
    VerdictKind.allGood => Icons.verified_rounded,
    VerdictKind.waiting => Icons.hourglass_empty_rounded,
    VerdictKind.lowMemory || VerdictKind.lowStorage => Icons.memory_rounded,
    VerdictKind.routeSlow => Icons.alt_route_rounded,
    VerdictKind.localLink => Icons.router_outlined,
    VerdictKind.dnsSlow => Icons.dns_outlined,
    _ => Icons.signal_cellular_connected_no_internet_4_bar_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lead = findings.first.tone;
    return Container(
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: lead.color.withValues(alpha: .08),
        border: Border.all(color: lead.color.withValues(alpha: .32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.t('verdictTitle'),
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: lead.color,
            ),
          ),
          for (final finding in findings) ...[
            const SizedBox(height: NcSpace.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(_icon(finding), size: 20, color: finding.tone.color),
                const SizedBox(width: NcSpace.sm),
                Expanded(
                  child: Text(
                    verdictText(strings, finding),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
