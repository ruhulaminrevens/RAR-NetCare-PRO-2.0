import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../models/network_profile.dart';
import '../services/network_check_service.dart';
import '../services/storage_service.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../core/latency_verdict.dart';
import '../widgets/reading_trend.dart';
import '../widgets/verdict_panel.dart';

class MonitorPage extends StatefulWidget {
  const MonitorPage({
    required this.strings,
    required this.active,
    required this.snapshot,
    required this.storage,
    this.service,
    this.showHeading = true,
    super.key,
  });

  final AppStrings strings;
  final bool active;
  final NetworkSnapshot? snapshot;
  final StorageService storage;
  final NetworkCheckService? service;

  /// Shows the page title; off when a parent page already shows one.
  final bool showHeading;

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> with WidgetsBindingObserver {
  static const _duration = Duration(minutes: 3);
  late final _service = widget.service ?? NetworkCheckService();
  final _samples = <CheckSample>[];
  final _elapsed = Stopwatch();
  Set<CheckTarget> _targets = {...CheckTarget.defaults};
  NetworkCheckReport? _report;
  DateTime? _startedAt;
  Timer? _sampler;
  Timer? _clock;
  Timer? _deadline;
  bool _foreground = true;
  bool _live = false;
  bool _sampling = false;
  bool _saving = false;
  String? _notice;
  int _generation = 0;

  bool get _fullCheck => _startedAt != null;
  String t(String key) => widget.strings.t(key);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadReport();
  }

  Future<void> _loadReport() async {
    try {
      final report = await widget.storage.loadNetworkCheck();
      if (mounted && _report == null) setState(() => _report = report);
    } on Exception {
      if (mounted) setState(() => _notice = 'checkLoadFailed');
    }
  }

  @override
  void didUpdateWidget(MonitorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    if (!widget.active || !_foreground) {
      if (_fullCheck) {
        unawaited(_finishFull());
      } else {
        _stopSampler();
      }
      return;
    }
    if ((_live || _fullCheck) && _sampler == null) {
      _sampler = Timer.periodic(
        Duration(seconds: _fullCheck ? 8 : 15),
        (_) => _capture(),
      );
      unawaited(_capture());
    } else if (!_live && !_fullCheck) {
      _stopSampler();
    }
  }

  void _stopSampler() {
    _sampler?.cancel();
    _sampler = null;
    _generation++;
    _sampling = false;
    _service.cancel();
  }

  Future<void> _capture() async {
    if (_sampling || _sampler == null) return;
    final generation = _generation;
    _sampling = true;
    try {
      final result = await _service.sample(
        targets: _targets,
        snapshot: widget.snapshot,
      );
      if (!mounted || generation != _generation || result == null) return;
      setState(() {
        _samples.add(result);
        if (!_fullCheck && _samples.length > 24) _samples.removeAt(0);
      });
    } finally {
      if (generation == _generation) _sampling = false;
    }
  }

  void _startFull() {
    if (_saving) return;
    _stopSampler();
    setState(() {
      _live = false;
      _notice = null;
      _samples.clear();
      _startedAt = DateTime.now();
      _elapsed
        ..reset()
        ..start();
    });
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _deadline = Timer(_duration, _finishFull);
    _sync();
  }

  Future<void> _finishFull() async {
    final started = _startedAt;
    if (started == null) return;
    _clock?.cancel();
    _deadline?.cancel();
    _elapsed.stop();
    _stopSampler();
    final report = NetworkCheckReport(
      startedAt: started,
      elapsed: _elapsed.elapsed > _duration ? _duration : _elapsed.elapsed,
      samples: List.unmodifiable(_samples),
    );
    setState(() {
      _startedAt = null;
      _saving = report.samples.isNotEmpty;
      _notice = report.samples.isEmpty ? 'noCompletedRounds' : null;
    });
    if (report.samples.isEmpty) return;
    try {
      await widget.storage.saveNetworkCheck(report);
      if (mounted) {
        setState(() {
          _report = report;
          _notice = 'reportSaved';
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _report = report;
          _notice = 'checkSaveFailed';
        });
      }
    } on StateError {
      if (mounted) {
        setState(() {
          _report = report;
          _notice = 'checkSaveFailed';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _deadline?.cancel();
    _stopSampler();
    super.dispose();
  }

  Future<void> _editTargets() async {
    final selection = {..._targets};
    final selected = await showDialog<Set<CheckTarget>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(t('editProbeTargets')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final target in CheckTarget.values)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(target.label),
                    subtitle: Text(target.method),
                    value: selection.contains(target),
                    onChanged: (value) => update(() {
                      if (value == true) {
                        selection.add(target);
                      } else {
                        selection.remove(target);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t('cancelAction')),
            ),
            FilledButton(
              onPressed: selection.isEmpty
                  ? null
                  : () => Navigator.pop(context, selection),
              child: Text(t('applyAction')),
            ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) {
      _stopSampler();
      setState(() {
        _targets = selected;
        _samples.clear();
      });
      _sync();
    }
  }

  String _storageLabel(int mb) =>
      mb >= 1024 ? '${(mb / 1024).toStringAsFixed(1)} GB' : '$mb MB';

  String _durationLabel(Duration duration) =>
      '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';

  Iterable<CheckTarget> _attempted(List<CheckSample> samples) =>
      CheckTarget.values.where(
        (target) => samples.any((sample) => sample.latency.containsKey(target)),
      );

  List<double?> _latencies(CheckTarget target, List<CheckSample> samples) =>
      samples.map((sample) => sample.latency[target]).toList();

  List<double?> _attempts(CheckTarget target, List<CheckSample> samples) =>
      _latencies(
        target,
        samples.where((sample) => sample.latency.containsKey(target)).toList(),
      );

  /// The median of the probes that answered, how many answered, and how
  /// many were tried.
  (double?, int, int) _stats(List<double?> values) {
    final valid = values.whereType<double>().toList()..sort();
    if (valid.isEmpty) return (null, 0, values.length);
    final middle = valid.length ~/ 2;
    final median = valid.length.isOdd
        ? valid[middle]
        : (valid[middle - 1] + valid[middle]) / 2;
    return (median, valid.length, values.length);
  }

  String _summary(List<double?> values) {
    final (median, ok, total) = _stats(values);
    if (median == null) return t('probeFailed');
    return '${median.toStringAsFixed(1)} ms · $ok/$total';
  }

  Widget _targetTile(CheckTarget target, List<CheckSample> samples) {
    final theme = Theme.of(context);
    final values = _latencies(target, samples);
    final reported =
        samples.isNotEmpty && samples.last.latency.containsKey(target);
    final last = reported ? values.last : null;
    final tone = NcTone.latency(last);
    final status = samples.isEmpty
        ? t('probeWaiting')
        : !reported
        ? t('notReported')
        : last == null
        ? t('probeFailed')
        : null;
    return Container(
      padding: const EdgeInsets.all(NcSpace.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: tone.color.withValues(alpha: .06),
        border: Border.all(color: tone.color.withValues(alpha: .28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: samples.isEmpty
                      ? NcPalette.idle
                      : last == null
                      ? NcPalette.poor
                      : tone.color,
                ),
              ),
              const SizedBox(width: NcSpace.sm),
              Expanded(
                child: Text(
                  target.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          Text(
            target.method,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: context.ncMuted),
          ),
          const SizedBox(height: NcSpace.sm),
          if (status != null)
            Text(
              status,
              style: theme.textTheme.titleSmall?.copyWith(
                color: last == null && reported
                    ? NcPalette.poor
                    : context.ncMuted,
              ),
            )
          else
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: last!.toStringAsFixed(1),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: tone.color,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  TextSpan(
                    text: ' ms',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.ncMuted,
                    ),
                  ),
                ],
              ),
            ),
          if (values.whereType<double>().length > 1) ...[
            const SizedBox(height: NcSpace.xs),
            ReadingTrend(
              values: values,
              label: target.label,
              height: 28,
              color: tone.color,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _copyReport(NetworkCheckReport report) async {
    // Only the aggregated timings, routes and radio range are copied.
    await Clipboard.setData(
      ClipboardData(
        text: [
          'RAR NetCare PRO — ${t('fullCheck')}',
          report.startedAt.toLocal().toIso8601String(),
          '${_durationLabel(report.elapsed)} · ${report.samples.length} ${t('checkRounds')}',
          report.routes.map(t).join(' · '),
          for (final target in _attempted(report.samples))
            '${target.label} (${target.method}): ${_summary(_attempts(target, report.samples))}',
          for (final finding in _reportVerdict(report))
            '• ${verdictText(widget.strings, finding)}',
        ].join('\n'),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('copied'))));
    }
  }

  /// The verdict over the last few rounds on the current route.
  List<VerdictFinding> _liveVerdict(CheckSample latest) {
    final recent = _samples
        .where((sample) => sample.route == latest.route)
        .toList();
    final window = recent.length > 5
        ? recent.sublist(recent.length - 5)
        : recent;
    return judgeLatency(
      mediansOf(window),
      route: latest.route,
      lowMemory: latest.lowMemory == true,
      freeStorageMb: latest.freeStorageMb,
    );
  }

  List<VerdictFinding> _reportVerdict(NetworkCheckReport report) {
    final routes = report.routes.where((route) => route != 'routeChanged');
    final last = report.samples.lastWhere(
      (sample) => sample.freeStorageMb != null,
      orElse: () => report.samples.last,
    );
    return judgeLatency(
      mediansOf(report.samples),
      route: routes.length == 1 ? routes.single : null,
      lowMemory: report.samples.any((sample) => sample.lowMemory == true),
      freeStorageMb: last.freeStorageMb,
    );
  }

  Widget _cardTitle(IconData icon, String title, {Widget? trailing}) => Row(
    children: [
      NcIconBadge(icon: icon, accent: NcAccent.tracker),
      const SizedBox(width: NcSpace.md),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      ?trailing,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: context.ncMuted);
    final report = _report;
    final latest = _samples.isEmpty ? null : _samples.last;
    final vpn = widget.snapshot?.hasVpn == true;
    final tailscale = widget.snapshot?.tailscaleDetected == true;
    return ListView(
      padding: ncPagePadding(
        context,
        top: widget.showHeading ? NcSpace.lg : NcSpace.sm,
      ),
      children: [
        if (widget.showHeading) ...[
          NcPageHeader(
            title: t('monitor'),
            icon: Icons.monitor_heart_outlined,
            accent: NcAccent.tracker,
          ),
          const SizedBox(height: NcSpace.lg),
        ],
        NcCard(
          accent: NcAccent.tracker.color,
          highlight: _fullCheck,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cardTitle(Icons.fact_check_outlined, t('fullCheck')),
              const SizedBox(height: NcSpace.sm),
              Text(t('fullCheckDescription'), style: muted),
              const SizedBox(height: NcSpace.md),
              if (_fullCheck) ...[
                LinearProgressIndicator(
                  value:
                      (_elapsed.elapsed.inMilliseconds /
                              _duration.inMilliseconds)
                          .clamp(0, 1)
                          .toDouble(),
                  semanticsLabel: t('fullCheck'),
                ),
                const SizedBox(height: NcSpace.sm),
                Text(
                  '${_durationLabel(_elapsed.elapsed)} / 3:00 · ${_samples.length} ${t('checkRounds')}',
                ),
                const SizedBox(height: NcSpace.sm),
              ],
              NcActions(
                children: [
                  FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : (_fullCheck ? _finishFull : _startFull),
                    icon: Icon(
                      _fullCheck
                          ? Icons.stop_rounded
                          : Icons.fact_check_outlined,
                    ),
                    label: Text(
                      t(_fullCheck ? 'stopAndSaveCheck' : 'startFullCheck'),
                    ),
                  ),
                ],
              ),
              if (_notice != null) ...[
                const SizedBox(height: NcSpace.sm),
                Text(t(_notice!), style: muted),
              ],
              if (_saving) Text(t('savingCheck'), style: muted),
            ],
          ),
        ),
        const SizedBox(height: 14),
        NcCard(
          accent: NcAccent.tracker.color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cardTitle(
                Icons.monitor_heart_outlined,
                t('liveLatency'),
                trailing: _live
                    ? NcTag(t('liveNow'), color: NcPalette.good)
                    : null,
              ),
              const SizedBox(height: NcSpace.sm),
              Text(t('liveLatencyDescription'), style: muted),
              if (vpn || tailscale || latest != null) ...[
                const SizedBox(height: NcSpace.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (latest != null)
                      NcTag(t(latest.route), color: NcPalette.azure),
                    if (latest?.route == 'wifi' && latest?.wifiRssi != null)
                      NcTag(
                        '${latest!.wifiRssi} dBm',
                        color: NcTone.wifiRssi(latest.wifiRssi).color,
                      ),
                    if (latest?.route == 'wifi' && latest?.linkMbps != null)
                      NcTag(
                        '${latest!.linkMbps} Mbps PHY',
                        color: NcPalette.violet,
                      ),
                    if (latest?.availableRamMb != null)
                      NcTag(
                        '${t('availableRam')} ${latest!.availableRamMb} MB',
                        color: NcPalette.idle,
                      ),
                    if (latest?.freeStorageMb != null)
                      NcTag(
                        '${t('freeStorage')} ${_storageLabel(latest!.freeStorageMb!)}',
                        color: latest.freeStorageMb! < lowStorageMb
                            ? NcPalette.fair
                            : NcPalette.idle,
                      ),
                    if (vpn) NcTag(t('vpnActive'), color: NcPalette.amber),
                    if (tailscale) NcTag('Tailscale', color: NcPalette.amber),
                  ],
                ),
              ],
              const SizedBox(height: NcSpace.md),
              Wrap(
                spacing: NcSpace.sm,
                runSpacing: NcSpace.sm,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _fullCheck || _saving
                        ? null
                        : () {
                            setState(() => _live = !_live);
                            _sync();
                          },
                    icon: Icon(
                      _live ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                    label: Text(t(_live ? 'stopMonitor' : 'startMonitor')),
                  ),
                  TextButton.icon(
                    onPressed: _fullCheck || _saving ? null : _editTargets,
                    icon: const Icon(Icons.tune_rounded),
                    label: Text(t('editProbeTargets')),
                  ),
                ],
              ),
              if (latest != null && _liveVerdict(latest).isNotEmpty) ...[
                const SizedBox(height: NcSpace.md),
                VerdictPanel(
                  strings: widget.strings,
                  findings: _liveVerdict(latest),
                ),
              ],
              const SizedBox(height: NcSpace.md),
              NcGrid(
                minWidth: 190,
                spacing: NcSpace.sm,
                children: [
                  for (final target in _targets) _targetTile(target, _samples),
                ],
              ),
              if (latest?.route == 'wifi' &&
                  _samples.any((sample) => sample.wifiRssi != null)) ...[
                const SizedBox(height: NcSpace.md),
                Text(t('signalStrength'), style: muted),
                ReadingTrend(
                  values: _samples
                      .map((sample) => sample.wifiRssi?.toDouble())
                      .toList(),
                  label: t('signalStrength'),
                ),
              ],
            ],
          ),
        ),
        if (report != null) ...[
          const SizedBox(height: 14),
          NcCard(
            accent: NcAccent.tracker.color,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cardTitle(Icons.assignment_outlined, t('latestCheck')),
                const SizedBox(height: NcSpace.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    NcTag(
                      MaterialLocalizations.of(context)
                          .formatMediumDate(report.startedAt.toLocal()),
                      color: NcPalette.azure,
                    ),
                    NcTag(
                      '${_durationLabel(report.elapsed)} · ${report.samples.length} ${t('checkRounds')}',
                      color: NcPalette.violet,
                    ),
                    for (final route in report.routes)
                      NcTag(t(route), color: NcPalette.teal),
                  ],
                ),
                const SizedBox(height: NcSpace.md),
                if (_reportVerdict(report).isNotEmpty) ...[
                  VerdictPanel(
                    strings: widget.strings,
                    findings: _reportVerdict(report),
                  ),
                  const SizedBox(height: NcSpace.md),
                ],
                Text(t('reportSummaryHint'), style: muted),
                const SizedBox(height: NcSpace.sm),
                NcGrid(
                  minWidth: 160,
                  children: [
                    for (final target in _attempted(report.samples))
                      if (_stats(_attempts(target, report.samples)) case (
                        final median,
                        final ok,
                        final total,
                      ))
                        NcStat(
                          label: target.label,
                          value: median?.toStringAsFixed(1) ?? t('probeFailed'),
                          unit: median == null ? null : 'ms',
                          caption: t('probeAnswered')
                              .replaceAll('{ok}', '$ok')
                              .replaceAll('{total}', '$total'),
                          tone: median == null
                              ? NcTone.poor
                              : NcTone.latency(median),
                        ),
                  ],
                ),
                const SizedBox(height: NcSpace.md),
                NcActions(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _copyReport(report),
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(t('copyReport')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
