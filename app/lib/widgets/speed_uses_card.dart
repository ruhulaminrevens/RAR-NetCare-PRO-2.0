import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/speed_uses.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/speed_test_result.dart';

/// Turns a speed test into plain answers: which everyday jobs run well,
/// and how long a 1 GB download takes.
class SpeedUsesCard extends StatelessWidget {
  const SpeedUsesCard({required this.strings, required this.result, super.key});

  final AppStrings strings;
  final SpeedTestResult? result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uses = speedUses(result);
    final seconds = oneGigabyteSeconds(result?.downloadMbps);
    return NcCard(
      accent: NcAccent.home.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const NcIconBadge(
                icon: Icons.task_alt_rounded,
                accent: NcAccent.home,
                size: 36,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Text(
                  strings.t('speedUsesTitle'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          if (result == null) ...[
            const SizedBox(height: NcSpace.sm),
            Text(
              strings.t('speedUsesEmpty'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.ncMuted,
              ),
            ),
          ],
          const SizedBox(height: NcSpace.md),
          NcGrid(
            minWidth: 190,
            maxColumns: 3,
            spacing: NcSpace.sm,
            children: [
              for (final (use, level) in uses)
                _UseTile(strings: strings, use: use, level: level),
            ],
          ),
          if (seconds != null) ...[
            const SizedBox(height: NcSpace.md),
            Row(
              children: [
                Icon(
                  Icons.download_for_offline_rounded,
                  size: 18,
                  color: context.ncMuted,
                ),
                const SizedBox(width: NcSpace.sm),
                Expanded(
                  child: Text(
                    strings
                        .t('speedOneGb')
                        .replaceAll('{t}', durationText(strings, seconds)),
                    style: theme.textTheme.bodySmall,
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

/// A short "6 min 40 s" style text for [seconds].
String durationText(AppStrings strings, double seconds) {
  final total = seconds.round();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final rest = total % 60;
  String fill(String key) => strings
      .t(key)
      .replaceAll('{h}', '$hours')
      .replaceAll('{m}', '$minutes')
      .replaceAll('{s}', '$rest');
  if (hours > 0) return fill('durHourMin');
  if (minutes > 0) return fill('durMinSec');
  return fill('durSec');
}

class _UseTile extends StatelessWidget {
  const _UseTile({
    required this.strings,
    required this.use,
    required this.level,
  });

  final AppStrings strings;
  final SpeedUse use;
  final UseLevel level;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, icon, label) = switch (level) {
      UseLevel.good => (NcPalette.good, Icons.check_circle_rounded, 'useGood'),
      UseLevel.fair => (NcPalette.fair, Icons.error_rounded, 'useFair'),
      UseLevel.poor => (NcPalette.poor, Icons.cancel_rounded, 'usePoor'),
      UseLevel.unknown => (
        NcPalette.idle,
        Icons.radio_button_unchecked_rounded,
        'useNeeds',
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NcSpace.md,
        vertical: NcSpace.sm + 2,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: color.withValues(alpha: .08),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: NcSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.t('use_${use.name}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  level == UseLevel.unknown
                      ? strings.t('use_${use.name}_need')
                      : strings.t(label),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: level == UseLevel.unknown ? context.ncMuted : color,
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
