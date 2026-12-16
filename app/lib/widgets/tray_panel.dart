import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../services/desktop_tray.dart';
import '../services/latency_probe.dart';
import '../services/live_meter.dart';

/// The small panel that opens from the Windows tray icon: live speed,
/// connection state and today's data at a glance.
class TrayPanel extends StatelessWidget {
  const TrayPanel({required this.tray, required this.strings, super.key});

  final DesktopTray tray;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tray,
    builder: (context, _) {
      final counter = tray.counter;
      final online = tray.connected;
      return Material(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [NcPalette.nightRaised, NcPalette.night],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(NcSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const NcIconBadge(
                      icon: Icons.speed_rounded,
                      accent: NcAccent.home,
                      size: NcIconSize.row,
                    ),
                    const SizedBox(width: NcSpace.sm),
                    const Expanded(
                      child: Text(
                        'RAR NetCare PRO',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Flexible(
                      child: NcTag(
                        tray.linkLabel,
                        color: online ? NcTone.good.color : NcTone.poor.color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NcSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: _Rate(
                        icon: Icons.south_rounded,
                        label: strings.t('liveDown'),
                        value: '${liveBytes(counter.downRate)}/s',
                        color: NcPalette.teal,
                      ),
                    ),
                    const SizedBox(width: NcSpace.sm),
                    Expanded(
                      child: _Rate(
                        icon: Icons.north_rounded,
                        label: strings.t('liveUp'),
                        value: '${liveBytes(counter.upRate)}/s',
                        color: NcPalette.violet,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NcSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: _Rate(
                        icon: Icons.network_ping_rounded,
                        label: strings.t('trayPing'),
                        value: online ? pingText(tray.latency.ping) : '–',
                        color: _toneColor(
                          online ? tray.latency.pingTone : LatencyTone.none,
                        ),
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: NcSpace.sm),
                    Expanded(
                      child: _Rate(
                        icon: Icons.signal_cellular_connected_no_internet_4_bar,
                        label: strings.t('trayLoss'),
                        value: online ? lossText(tray.latency.loss) : '–',
                        color: _toneColor(
                          online ? tray.latency.lossTone : LatencyTone.none,
                        ),
                        compact: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NcSpace.sm),
                Container(
                  padding: const EdgeInsets.all(NcSpace.md),
                  decoration: BoxDecoration(
                    color: NcPalette.nightSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: NcPalette.nightLine),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.data_usage_rounded,
                        color: NcPalette.amber,
                        size: 20,
                      ),
                      const SizedBox(width: NcSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${strings.t('liveToday')}  ${liveBytes(counter.total)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '↓ ${liveBytes(counter.down)}   ↑ ${liveBytes(counter.up)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: NcPalette.idle,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: tray.openFull,
                  icon: const Icon(Icons.open_in_full_rounded, size: 18),
                  label: Text(strings.t('trayOpenApp')),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Color _toneColor(LatencyTone tone) => switch (tone) {
  LatencyTone.good => NcTone.good.color,
  LatencyTone.fair => NcTone.fair.color,
  LatencyTone.poor => NcTone.poor.color,
  LatencyTone.none => NcTone.neutral.color,
};

class _Rate extends StatelessWidget {
  const _Rate({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  /// A shorter card for ping and loss, under the two speeds.
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: NcSpace.md,
      vertical: compact ? NcSpace.sm : NcSpace.md,
    ),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [color.withValues(alpha: .22), color.withValues(alpha: .06)],
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: .45)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: NcSpace.xs),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: NcSpace.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 17 : 22,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    ),
  );
}
