import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../models/network_profile.dart';
import '../services/network_check_service.dart';
import '../services/storage_service.dart';
import '../design/nc_tokens.dart';
import '../widgets/netcare_widgets.dart';
import '../widgets/reading_trend.dart';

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

  String _summary(List<double?> values) {
    final valid = values.whereType<double>().toList()..sort();
    if (valid.isEmpty) return t('probeFailed');
    final middle = valid.length ~/ 2;
    final median = valid.length.isOdd
        ? valid[middle]
        : (valid[middle - 1] + valid[middle]) / 2;
    return '${median.toStringAsFixed(1)} ms · ${valid.length}/${values.length}';
  }

  Widget _targetRow(CheckTarget target, List<CheckSample> samples) {
    final values = _latencies(target, samples);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(target.label, style: Theme.of(context).textTheme.titleSmall),
          Text(target.method),
          if (samples.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              samples.last.latency.containsKey(target)
                  ? values.last == null
                        ? t('probeFailed')
                        : '${values.last!.toStringAsFixed(1)} ms'
                  : t('notReported'),
            ),
            ReadingTrend(values: values, label: target.label),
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
        ].join('\n'),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('copied'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final latest = _samples.isEmpty ? null : _samples.last;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        NcSpace.page(MediaQuery.sizeOf(context).width),
        widget.showHeading ? 20 : 8,
        NcSpace.page(MediaQuery.sizeOf(context).width),
        120,
      ),
      children: [
        if (widget.showHeading) ...[
          Text(t('monitor'), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 18),
        ],
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('fullCheck'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(t('fullCheckDescription')),
              const SizedBox(height: 12),
              if (_fullCheck) ...[
                LinearProgressIndicator(
                  value:
                      (_elapsed.elapsed.inMilliseconds /
                              _duration.inMilliseconds)
                          .clamp(0, 1)
                          .toDouble(),
                  semanticsLabel: t('fullCheck'),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_durationLabel(_elapsed.elapsed)} / 3:00 · ${_samples.length} ${t('checkRounds')}',
                ),
              ],
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : (_fullCheck ? _finishFull : _startFull),
                icon: Icon(
                  _fullCheck ? Icons.stop_rounded : Icons.fact_check_outlined,
                ),
                label: Text(
                  t(_fullCheck ? 'stopAndSaveCheck' : 'startFullCheck'),
                ),
              ),
              if (_notice != null) Text(t(_notice!)),
              if (_saving) Text(t('savingCheck')),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('liveLatency'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(t('liveLatencyDescription')),
              if (widget.snapshot?.hasVpn == true ||
                  widget.snapshot?.tailscaleDetected == true)
                Text(
                  [
                    if (widget.snapshot?.hasVpn == true) t('vpnActive'),
                    if (widget.snapshot?.tailscaleDetected == true) 'Tailscale',
                  ].join(' · '),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _fullCheck || _saving
                        ? null
                        : () {
                            setState(() => _live = !_live);
                            _sync();
                          },
                    child: Text(t(_live ? 'stopMonitor' : 'startMonitor')),
                  ),
                  TextButton(
                    onPressed: _fullCheck || _saving ? null : _editTargets,
                    child: Text(t('editProbeTargets')),
                  ),
                ],
              ),
              if (latest != null) ...[
                Text('${t('connection')} · ${t(latest.route)}'),
                if (latest.route == 'wifi')
                  Text(
                    '${t('wifi')} · ${latest.wifiRssi == null ? t('notReported') : '${latest.wifiRssi} dBm'} · ${latest.linkMbps == null ? t('notReported') : '${latest.linkMbps} Mbps PHY'}',
                  ),
                if (latest.availableRamMb != null)
                  Text('${t('availableRam')} · ${latest.availableRamMb} MB'),
                ReadingTrend(
                  values: _samples
                      .map((sample) => sample.wifiRssi?.toDouble())
                      .toList(),
                  label: t('signalStrength'),
                ),
              ],
              for (final target in _targets) _targetRow(target, _samples),
            ],
          ),
        ),
        if (report != null) ...[
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t('latestCheck'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  MaterialLocalizations.of(context)
                      .formatMediumDate(report.startedAt.toLocal()),
                ),
                Text(
                  '${_durationLabel(report.elapsed)} · ${report.samples.length} ${t('checkRounds')}',
                ),
                Text(report.routes.map(t).join(' · ')),
                const SizedBox(height: 8),
                Text(t('reportSummaryHint')),
                for (final target in _attempted(report.samples))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${target.label} · ${_summary(_attempts(target, report.samples))}',
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _copyReport(report),
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(t('copyReport')),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
