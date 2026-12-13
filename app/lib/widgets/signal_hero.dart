import 'package:material_ui/material_ui.dart';

import '../core/signal_insights.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';

typedef Translate = String Function(String key);

NcTone _toneOf(SignalLevel level) => switch (level) {
  SignalLevel.excellent || SignalLevel.good => NcTone.good,
  SignalLevel.fair => NcTone.fair,
  SignalLevel.weak => NcTone.poor,
  SignalLevel.unknown => NcTone.neutral,
};

/// The big reading at the top of the Wi-Fi and mobile pages: strength, a
/// verdict, a rough distance, what the link is ready for and what to fix.
class SignalHeroCard extends StatelessWidget {
  const SignalHeroCard({
    required this.t,
    required this.accent,
    required this.icon,
    required this.title,
    required this.level,
    required this.reading,
    required this.unit,
    this.distanceLabel,
    this.distance,
    this.distanceHint,
    this.useCases = const [],
    this.problems = const [],
    this.footer,
    super.key,
  });

  final Translate t;
  final NcAccent accent;
  final IconData icon;
  final String title;
  final SignalLevel level;
  final int? reading;
  final String unit;
  final String? distanceLabel;
  final DistanceRange? distance;
  final String? distanceHint;
  final List<UseCase> useCases;
  final List<SignalProblem> problems;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = _toneOf(level);
    final distance = this.distance;
    return Padding(
      padding: const EdgeInsets.only(bottom: NcSpace.lg),
      child: NcCard(
        accent: accent.color,
        highlight: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                NcIconBadge(icon: icon, accent: accent),
                const SizedBox(width: NcSpace.md),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                NcTag(t(level.key), color: tone.color),
              ],
            ),
            const SizedBox(height: NcSpace.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.bottomStart,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        AnimatedSwitcher(
                          duration: NcMotion.medium,
                          child: Text(
                            reading?.toString() ?? '–',
                            key: ValueKey(reading),
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: tone.color,
                            ),
                          ),
                        ),
                        const SizedBox(width: NcSpace.xs),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(unit, style: theme.textTheme.titleSmall),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: NcSpace.md),
                NcSignalBars(level: level.bars, color: tone.color, height: 34),
              ],
            ),
            if (distance != null && distanceLabel != null) ...[
              const SizedBox(height: NcSpace.md),
              Row(
                children: [
                  Icon(Icons.straighten_rounded, size: 18, color: accent.color),
                  const SizedBox(width: NcSpace.sm),
                  Expanded(child: Text(distanceLabel!)),
                  Text(
                    distance.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (distanceHint != null)
                Padding(
                  padding: const EdgeInsets.only(top: NcSpace.xs),
                  child: Text(
                    distanceHint!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
                ),
            ],
            if (useCases.isNotEmpty) ...[
              const SizedBox(height: NcSpace.lg),
              Text(t('goodFor'), style: theme.textTheme.labelLarge),
              const SizedBox(height: NcSpace.sm),
              Wrap(
                spacing: NcSpace.sm,
                runSpacing: NcSpace.sm,
                children: [
                  for (final use in useCases)
                    _UseChip(label: t(use.key), ready: use.ready),
                ],
              ),
            ],
            for (final problem in problems) ...[
              const SizedBox(height: NcSpace.md),
              _ProblemTile(title: t(problem.titleKey), fix: t(problem.fixKey)),
            ],
            if (footer != null) ...[
              const SizedBox(height: NcSpace.md),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

class _UseChip extends StatelessWidget {
  const _UseChip({required this.label, required this.ready});

  final String label;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final color = ready ? NcPalette.good : context.ncMuted;
    return Semantics(
      label: label,
      value: ready ? 'ready' : 'not ready',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: ready ? 0.14 : 0.08),
          borderRadius: const BorderRadius.all(NcRadius.pill),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                ready
                    ? Icons.check_circle_rounded
                    : Icons.remove_circle_outline,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProblemTile extends StatelessWidget {
  const _ProblemTile({required this.title, required this.fix});

  final String title;
  final String fix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NcPalette.fair.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.all(NcRadius.md),
        border: Border.all(color: NcPalette.fair.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(NcSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.tips_and_updates_rounded,
              color: NcPalette.fair,
              size: 20,
            ),
            const SizedBox(width: NcSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(fix, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// SIM cards in the phone, with the one that carries mobile data marked.
class SimCards extends StatelessWidget {
  const SimCards({required this.t, required this.sims, super.key});

  final Translate t;
  final List<Map<String, Object?>> sims;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: NcSpace.sm,
    runSpacing: NcSpace.sm,
    children: [
      for (final sim in sims)
        _SimChip(
          label: [
            if (sim['slot'] != null) 'SIM ${sim['slot']}',
            (sim['carrier'] as String?) ?? t('notReported'),
          ].join(' · '),
          data: sim['data'] == true,
          dataLabel: t('dataSim'),
        ),
    ],
  );
}

class _SimChip extends StatelessWidget {
  const _SimChip({
    required this.label,
    required this.data,
    required this.dataLabel,
  });

  final String label;
  final bool data;
  final String dataLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: data ? NcAccent.wifi.gradient : null,
        color: data ? null : context.ncSurface,
        borderRadius: const BorderRadius.all(NcRadius.md),
        border: Border.all(color: data ? Colors.transparent : context.ncLine),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sim_card_rounded,
              size: 18,
              color: data ? Colors.white : context.ncMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                data ? '$label · $dataLabel' : label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: data ? Colors.white : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
