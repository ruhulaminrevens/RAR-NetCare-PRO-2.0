import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/isp_report.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/speed_test_result.dart';
import '../services/storage_service.dart';

String _fill(String text, Map<String, String> values) {
  var out = text;
  values.forEach((key, value) => out = out.replaceAll('{$key}', value));
  return out;
}

/// Average download for each part of the day, as four bars.
class DayPartCard extends StatelessWidget {
  const DayPartCard({required this.strings, required this.summary, super.key});

  final AppStrings strings;
  final IspSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final values = summary.byDayPart;
    final top = values.values.fold<double>(0, (a, b) => b > a ? b : a);
    final timing = summary.fastestAndSlowest;
    return NcCard(
      accent: NcAccent.isp.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            timing == null
                ? strings.t('dayPartNeedMore')
                : _fill(strings.t('dayPartFastest'), {
                    'fast': strings.t(timing.$1.key),
                    'slow': strings.t(timing.$2.key),
                  }),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: NcSpace.lg),
          SizedBox(
            height: 132,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final part in DayPart.values)
                  Expanded(
                    child: _DayBar(
                      label: strings.t(part.key),
                      hours: part.hours,
                      value: values[part],
                      share: top <= 0 || values[part] == null
                          ? 0
                          : values[part]! / top,
                      best: timing?.$1 == part,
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

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.label,
    required this.hours,
    required this.value,
    required this.share,
    required this.best,
  });

  final String label;
  final String hours;
  final double? value;
  final double share;
  final bool best;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.ncMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value == null ? '—' : value!.toStringAsFixed(0),
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: best ? NcPalette.magenta : null,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: share.clamp(0.04, 1).toDouble()),
                duration: MediaQuery.maybeDisableAnimationsOf(context) ?? false
                    ? Duration.zero
                    : NcMotion.slow,
                curve: NcMotion.curve,
                builder: (context, factor, _) => FractionallySizedBox(
                  heightFactor: value == null ? 0.04 : factor,
                  widthFactor: .62,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: NcRadius.sm,
                        bottom: Radius.circular(4),
                      ),
                      color: value == null ? context.ncLine : null,
                      gradient: value == null
                          ? null
                          : LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: best
                                  ? const [NcPalette.violet, NcPalette.magenta]
                                  : [
                                      NcPalette.violet.withValues(alpha: .45),
                                      NcPalette.azure.withValues(alpha: .7),
                                    ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
          Text(
            hours,
            style: theme.textTheme.labelSmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// The person's own view of a provider: a star rating, their plan speed and a
/// short note, all kept only on this device, plus a report they can copy.
class IspNotesCard extends StatefulWidget {
  const IspNotesCard({
    required this.strings,
    required this.provider,
    required this.asn,
    required this.location,
    required this.results,
    required this.storage,
    super.key,
  });

  final AppStrings strings;
  final String provider;
  final int? asn;
  final String? location;
  final List<SpeedTestResult> results;
  final StorageService storage;

  @override
  State<IspNotesCard> createState() => _IspNotesCardState();
}

class _IspNotesCardState extends State<IspNotesCard> {
  IspNote _note = const IspNote();
  bool _loaded = false;
  bool _showReport = false;
  final _plan = TextEditingController();
  final _text = TextEditingController();

  String t(String key) => widget.strings.t(key);

  @override
  void initState() {
    super.initState();
    widget.storage.ispNotesRevision.addListener(_refresh);
    _load();
  }

  @override
  void didUpdateWidget(IspNotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) _load();
  }

  @override
  void dispose() {
    widget.storage.ispNotesRevision.removeListener(_refresh);
    _plan.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final notes = await widget.storage.loadIspNotes();
    if (!mounted) return;
    final note = notes[widget.provider] ?? const IspNote();
    setState(() {
      _note = note;
      _loaded = true;
      _plan.text = note.planMbps == null
          ? ''
          : note.planMbps!.toStringAsFixed(note.planMbps! % 1 == 0 ? 0 : 1);
      _text.text = note.note;
    });
  }

  Future<void> _save(IspNote Function(IspNote note) update) async {
    setState(() => _note = update(_note));
    final saved = await widget.storage.updateIspNote(widget.provider, update);
    if (mounted) setState(() => _note = saved);
  }

  /// Picks up changes another card saved, such as a price set while
  /// comparing ISPs, without disturbing what is being typed here.
  Future<void> _refresh() async {
    final notes = await widget.storage.loadIspNotes();
    if (!mounted) return;
    final note = notes[widget.provider] ?? const IspNote();
    setState(() {
      if (note.planMbps != _note.planMbps &&
          double.tryParse(_plan.text) != note.planMbps) {
        _plan.text = note.planMbps == null
            ? ''
            : note.planMbps!.toStringAsFixed(note.planMbps! % 1 == 0 ? 0 : 1);
      }
      _note = note.copyWith(note: _text.text);
    });
  }

  String get _report => buildIspReport(
    t: t,
    provider: widget.provider,
    asn: widget.asn,
    location: widget.location,
    summary: IspSummary.of(widget.results),
    note: _note,
    now: DateTime.now(),
  );

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _report));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(t('ispReportCopied'))));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = IspSummary.of(widget.results);
    final share = summary.planShare(_note.planMbps);
    final steady = summary.steadyShare;
    return NcCard(
      accent: NcAccent.isp.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t('myRating'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(Icons.lock_rounded, size: 14, color: context.ncMuted),
              const SizedBox(width: 4),
              Text(
                t('savedOnDevice'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: context.ncMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.sm),
          Wrap(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  key: ValueKey('ispStar$star'),
                  tooltip: '$star/5',
                  visualDensity: VisualDensity.compact,
                  onPressed: !_loaded
                      ? null
                      : () {
                          // Decide once, so the toggle isn't applied twice.
                          final rating = _note.rating == star ? null : star;
                          _save((note) => note.copyWith(rating: () => rating));
                        },
                  icon: Icon(
                    (_note.rating ?? 0) >= star
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: (_note.rating ?? 0) >= star
                        ? NcPalette.amber
                        : context.ncMuted,
                    size: 30,
                  ),
                ),
            ],
          ),
          const SizedBox(height: NcSpace.md),
          TextField(
            key: const ValueKey('ispPlan'),
            controller: _plan,
            enabled: _loaded,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: InputDecoration(
              labelText: t('planSpeed'),
              suffixText: 'Mbps',
              helperText: t('planSpeedHint'),
              prefixIcon: const Icon(Icons.speed_rounded),
            ),
            onChanged: (value) {
              final plan = double.tryParse(value);
              _save(
                (note) => note.copyWith(
                  planMbps: () => plan == null || plan <= 0 ? null : plan,
                ),
              );
            },
          ),
          const SizedBox(height: NcSpace.md),
          TextField(
            key: const ValueKey('ispNote'),
            controller: _text,
            enabled: _loaded,
            maxLines: 3,
            minLines: 1,
            maxLength: 280,
            decoration: InputDecoration(
              labelText: t('myNote'),
              hintText: t('myNoteHint'),
              prefixIcon: const Icon(Icons.edit_note_rounded),
            ),
            onChanged: (value) => _save((note) => note.copyWith(note: value)),
          ),
          if (share != null || steady != null) ...[
            const SizedBox(height: NcSpace.sm),
            NcGrid(
              minWidth: 140,
              children: [
                if (share != null)
                  NcStat(
                    label: t('planDelivered'),
                    value: '${(share * 100).round()}',
                    unit: '%',
                    caption: t('planDeliveredCaption'),
                    tone: share >= .8
                        ? NcTone.good
                        : share >= .5
                        ? NcTone.fair
                        : NcTone.poor,
                    icon: Icons.verified_rounded,
                  ),
                if (steady != null)
                  NcStat(
                    label: t('steadyTests'),
                    value: '${(steady * 100).round()}',
                    unit: '%',
                    caption: t('steadyTestsCaption'),
                    tone: steady >= .8
                        ? NcTone.good
                        : steady >= .6
                        ? NcTone.fair
                        : NcTone.poor,
                    icon: Icons.equalizer_rounded,
                  ),
              ],
            ),
          ],
          const SizedBox(height: NcSpace.lg),
          Wrap(
            spacing: NcSpace.sm,
            runSpacing: NcSpace.sm,
            children: [
              FilledButton.icon(
                key: const ValueKey('ispCopyReport'),
                onPressed: _copy,
                icon: const Icon(Icons.copy_all_rounded),
                label: Text(t('copyIspReport')),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _showReport = !_showReport),
                icon: Icon(
                  _showReport
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                ),
                label: Text(
                  _showReport ? t('hideIspReport') : t('previewIspReport'),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: NcMotion.medium,
            curve: NcMotion.curve,
            child: _showReport
                ? Container(
                    margin: const EdgeInsets.only(top: NcSpace.md),
                    padding: const EdgeInsets.all(NcSpace.md),
                    decoration: BoxDecoration(
                      color: context.ncLine.withValues(alpha: .35),
                      borderRadius: const BorderRadius.all(NcRadius.sm),
                    ),
                    child: SelectableText(
                      _report,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        height: 1.5,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: NcSpace.sm),
          Text(
            t('ispReportPrivacy'),
            style: theme.textTheme.labelSmall?.copyWith(color: context.ncMuted),
          ),
        ],
      ),
    );
  }
}
