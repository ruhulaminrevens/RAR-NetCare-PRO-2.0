import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'measurement.dart';
import 'vpn_observation.dart';

const _canvas = Color(0xff0b1019);
const _surface = Color(0xff131c2a);
const _stroke = Color(0xff26354a);
const _ink = Color(0xfff0f5ff);
const _muted = Color(0xffa3b4ca);
const _mint = Color(0xff69eaca);
const _blue = Color(0xffa6baff);

void main() => runApp(const NetCareApp());

class NetCareApp extends StatelessWidget {
  const NetCareApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RAR NetCare PRO',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: const ColorScheme.dark(
        primary: _mint,
        onPrimary: Color(0xff06221e),
        secondary: _blue,
        surface: _surface,
        onSurface: _ink,
      ),
      scaffoldBackgroundColor: _canvas,
      useMaterial3: true,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: _canvas,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    home: const Dashboard(),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  Target _target = const Target.demo();
  Measurement? _active;
  Stage? _stage;
  Report? _report;
  String? _error;
  VpnObservation _vpn = VpnObservation.unknown;
  ({VpnObservation observation, Report report})? _baseline;
  ({VpnObservation observation, Report report})? _tunnel;
  bool _readingVpn = false;

  @override
  void initState() {
    super.initState();
    _refreshVpn();
  }

  Future<void> _refreshVpn() async {
    if (_readingVpn || _active != null) return;
    setState(() => _readingVpn = true);
    final observation = await readVpnObservation();
    if (!mounted) return;
    setState(() {
      _vpn = observation;
      _readingVpn = false;
    });
  }

  @override
  void dispose() {
    _active?.cancel();
    super.dispose();
  }

  Future<void> _settings() async {
    final result = await showDialog<Target>(
      context: context,
      builder: (context) => _TargetDialog(initial: _target),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (_target.origin != result.origin || _target.size != result.size ||
          _target.token != result.token) {
        _baseline = null;
        _tunnel = null;
      }
      _target = result;
      _report = null;
      _error = null;
    });
  }

  Future<void> _run() async {
    if (_active != null || _readingVpn) return;
    final run = Measurement(_target, (stage) {
      if (mounted) setState(() => _stage = stage);
    });
    setState(() {
      _active = run;
      _stage = Stage.connecting;
      _error = null;
      _report = null;
    });
    try {
      final before = _target.isDemo ? VpnObservation.unknown : await readVpnObservation();
      final result = await run.run();
      final after = result.demo ? _vpn : await readVpnObservation();
      if (mounted && identical(_active, run)) {
        setState(() {
          _report = result;
          _vpn = after;
          if (!result.demo && before == after) {
            final sample = (observation: after, report: result);
            switch (after.comparisonSide) {
              case true: _tunnel = sample;
              case false: _baseline = sample;
              case null: break;
            }
          }
        });
      }
    } catch (error) {
      if (mounted && identical(_active, run)) {
        setState(() {
          _error = error is MeasurementError ? error.message : 'The measurement engine could not finish. Check the endpoint and retry.';
        });
      }
    } finally {
      if (mounted && identical(_active, run)) {
        setState(() {
          _active = null;
          _stage = null;
        });
      }
    }
  }

  Future<void> _copyReport() async {
    final report = _report;
    if (report == null) return;
    await Clipboard.setData(ClipboardData(text: report.export()));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('JSON report copied')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, window) => SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: window.maxWidth >= 700 ? 38 : 18,
            vertical: 20,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(onSettings: _active == null ? _settings : null),
                  SizedBox(height: window.maxWidth >= 700 ? 40 : 26),
                  Text(
                    'Network measurement',
                    style: TextStyle(
                      fontSize: window.maxWidth >= 700 ? 38 : 28,
                      letterSpacing: -.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Check throughput and see how latency changes during transfers.',
                    style: TextStyle(color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 24),
                  LayoutBuilder(
                    builder: (context, bounds) {
                      final hero = _Instrument(
                        target: _target,
                        stage: _stage,
                        report: _report,
                        error: _error,
                        onAction: _active == null ? _run : _active!.cancel,
                      );
                      final results = _Results(
                        report: _report,
                        onCopy: _copyReport,
                      );
                      if (bounds.maxWidth < 825) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [hero, const SizedBox(height: 16), results],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: hero),
                          const SizedBox(width: 18),
                          Expanded(flex: 6, child: results),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _VpnComparison(
                    observation: _vpn,
                    baseline: _baseline,
                    tunnel: _tunnel,
                    onRefresh: _active == null && !_readingVpn ? _refreshVpn : null,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Latency uses HTTP probes. Results apply to the selected endpoint.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _VpnComparison extends StatelessWidget {
  const _VpnComparison({
    required this.observation,
    required this.baseline,
    required this.tunnel,
    required this.onRefresh,
  });

  final VpnObservation observation;
  final ({VpnObservation observation, Report report})? baseline;
  final ({VpnObservation observation, Report report})? tunnel;
  final VoidCallback? onRefresh;

  String _speed(double? value) =>
      value == null ? 'Unavailable' : '${value.toStringAsFixed(2)} Mbps';

  Widget _reading(({VpnObservation observation, Report report}) sample) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        '${sample.observation.label}\n'
        'Download ${_speed(sample.report.download.value)}'
        ' · Upload ${_speed(sample.report.upload.value)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('VPN comparison', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh VPN status',
              onPressed: onRefresh,
            ),
          ],
        ),
        Text(observation.label),
        const SizedBox(height: 6),
        const Text(
          'Run Live HTTPS twice with the same endpoint and budget. '
          'Change the VPN or Tailscale exit node between runs. '
          'Split tunnel rules may affect which path the test uses.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
        if (baseline != null) _reading(baseline!),
        if (tunnel != null) _reading(tunnel!),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.onSettings});
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: _mint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.graphic_eq, color: Color(0xff06221e)),
      ),
      const SizedBox(width: 12),
      const Expanded(
        child: Text.rich(
          TextSpan(
            text: 'RAR NetCare',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            children: [
              TextSpan(
                text: ' PRO',
                style: TextStyle(color: _mint),
              ),
            ],
          ),
        ),
      ),
      IconButton.outlined(
        onPressed: onSettings,
        tooltip: 'Change test endpoint',
        icon: const Icon(Icons.tune),
      ),
    ],
  );
}

class _Instrument extends StatelessWidget {
  const _Instrument({
    required this.target,
    required this.stage,
    required this.report,
    required this.error,
    required this.onAction,
  });
  final Target target;
  final Stage? stage;
  final Report? report;
  final String? error;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final result = report?.download.value;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                target.isDemo ? Icons.memory : Icons.lock_outline,
                size: 17,
                color: _mint,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(target.isDemo ? 'Local demo' : 'Live HTTPS'),
              ),
              Text(
                '${target.size * 2} MiB payload',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            target.origin?.host ?? 'Simulated link on this device',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
          Center(
            child: SizedBox(
              width: 235,
              height: 222,
              child: CustomPaint(
                painter: _DialPainter(
                  stage?.progress ?? (report == null ? 0 : 1),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (result != null) ...[
                        Text(
                          result.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 39,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          'Mbps download',
                          style: TextStyle(color: _muted),
                        ),
                      ] else ...[
                        Icon(
                          stage == null ? Icons.speed : Icons.sensors,
                          size: 36,
                          color: _mint,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          stage?.label ??
                              (report == null
                                  ? 'Ready to test'
                                  : 'Test completed'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _muted, fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (error != null) ...[
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onAction,
              icon: Icon(
                stage == null ? Icons.play_arrow_rounded : Icons.stop_rounded,
              ),
              label: Text(
                stage == null ? 'Run measurement' : 'Cancel measurement',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) * .39;
    final outline = Paint()
      ..color = _stroke
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius * .82, outline);
    canvas.drawCircle(center, radius * 1.11, outline);
    for (var i = 0; i < 48; i++) {
      final angle = i * math.pi / 24;
      final vector = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + vector * radius * (i % 4 == 0 ? 1.00 : 1.04),
        center + vector * radius * 1.08,
        outline,
      );
    }
    const start = math.pi * .75;
    const span = math.pi * 1.5;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    outline.strokeWidth = 4;
    outline.strokeCap = StrokeCap.round;
    canvas.drawArc(bounds, start, span, false, outline);
    final active = Paint()
      ..shader = const SweepGradient(colors: [_blue, _mint, _blue])
          .createShader(bounds)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      bounds,
      start,
      span * math.max(.045, progress),
      false,
      active,
    );
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) =>
      progress != oldDelegate.progress;
}

class _Results extends StatelessWidget {
  const _Results({required this.report, required this.onCopy});
  final Report? report;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Measurement results',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, bounds) {
            final down = _Metric(
              icon: Icons.south_rounded,
              label: 'Download',
              color: _mint,
              reading: report?.download,
            );
            final up = _Metric(
              icon: Icons.north_rounded,
              label: 'Upload',
              color: _blue,
              reading: report?.upload,
            );
            if (bounds.maxWidth < 270) {
              return Column(children: [down, const SizedBox(height: 8), up]);
            }
            return Row(
              children: [
                Expanded(child: down),
                const SizedBox(width: 10),
                Expanded(child: up),
              ],
            );
          },
        ),
        const SizedBox(height: 17),
        const Text(
          'HTTP latency',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        _LatencyRow('Idle', report?.idle),
        _LatencyRow('During download', report?.downloadLoad),
        _LatencyRow('During upload', report?.uploadLoad),
        if (report != null) ...[
          const SizedBox(height: 12),
          Text(
            '${report!.engine} · ${report!.demo ? 'Local demo' : report!.endpoint}',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onCopy,
              icon: const Icon(Icons.copy_all_outlined, size: 17),
              label: const Text('Copy JSON report'),
            ),
          ),
        ],
      ],
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.label,
    required this.color,
    this.reading,
  });
  final IconData icon;
  final Color color;
  final String label;
  final Reading? reading;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: _canvas,
      border: Border.all(color: _stroke),
      borderRadius: BorderRadius.circular(12),
    ),
    padding: const EdgeInsets.all(13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(height: 5),
        Text(label, style: const TextStyle(color: _muted, fontSize: 13)),
        const SizedBox(height: 4),
        Text(
          reading?.value?.toStringAsFixed(2) ?? '—',
          style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
        ),
        Text(
          reading != null && reading!.value == null
              ? 'Sample too short'
              : 'Mbps',
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class _LatencyRow extends StatelessWidget {
  const _LatencyRow(this.label, this.probe);
  final String label;
  final Probe? probe;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _stroke)),
    ),
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              if (probe != null)
                Text(
                  '${probe!.successful} successful · ${probe!.failed} failed',
                  style: const TextStyle(fontSize: 11, color: _muted),
                ),
            ],
          ),
        ),
        Text(
          probe?.value == null ? '—' : '${probe!.value!.toStringAsFixed(2)} ms',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _stroke),
    ),
    child: child,
  );
}

class _TargetDialog extends StatefulWidget {
  const _TargetDialog({required this.initial});
  final Target initial;
  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  late final origin = TextEditingController(
    text: widget.initial.origin?.toString(),
  );
  late final token = TextEditingController(text: widget.initial.token);
  late bool demo = widget.initial.isDemo;
  late int size = demo ? 8 : widget.initial.size;
  String? issue;

  @override
  void dispose() {
    origin.dispose();
    token.dispose();
    super.dispose();
  }

  void _save() {
    if (demo) {
      Navigator.pop(context, const Target.demo());
      return;
    }
    final url = Target.parseOrigin(origin.text);
    if (url == null || !Target.validToken(token.text)) {
      setState(() {
        issue = url == null
            ? 'Enter an HTTPS origin such as https://speed.example.com.'
            : 'Enter a 32–256 character bearer token, or leave it blank if the endpoint allows access.';
      });
      return;
    }
    Navigator.pop(context, Target.live(url, token.text, size));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Test endpoint'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Local demo')),
                ButtonSegment(value: false, label: Text('Live HTTPS')),
              ],
              selected: {demo},
              onSelectionChanged: (value) => setState(() {
                demo = value.single;
                issue = null;
              }),
            ),
            const SizedBox(height: 16),
            if (demo)
              const Text(
                'The demo uses a paced connection on this device. It measures neither Wi-Fi nor ISP speed.',
              )
            else ...[
              TextField(
                controller: origin,
                keyboardType: TextInputType.url,
                autofillHints: const [],
                decoration: const InputDecoration(labelText: 'HTTPS origin'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: token,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Access token',
                  helperText: 'Kept during this app session',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: size,
                decoration: const InputDecoration(
                  labelText: 'Payload per direction',
                ),
                items: [1, 8, 32, 64]
                    .map(
                      (amount) => DropdownMenuItem(
                        value: amount,
                        child: Text('$amount MiB'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) size = value;
                },
              ),
              if (issue != null) ...[
                const SizedBox(height: 10),
                Text(
                  issue!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Use endpoint')),
    ],
  );
}
