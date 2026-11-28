import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../measurement.dart';
import '../models/network_profile.dart';
import '../widgets/netcare_widgets.dart';

class MonitorPage extends StatefulWidget {
  const MonitorPage({
    required this.strings,
    required this.active,
    required this.snapshot,
    super.key,
  });
  final AppStrings strings;
  final bool active;
  final NetworkSnapshot? snapshot;

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> with WidgetsBindingObserver {
  final _samples = <({DateTime time, double? latency})>[];
  Timer? _timer;
  HttpClient? _client;
  bool _requested = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    final enabled = _requested && _foreground && widget.active;
    if (enabled && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 15), (_) => _probe());
      unawaited(_probe());
    } else if (!enabled) {
      _timer?.cancel();
      _timer = null;
      _client?.close(force: true);
      _client = null;
    }
  }

  Future<void> _probe() async {
    if (_client != null) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3)
      ..findProxy = (_) => 'DIRECT';
    _client = client;
    final timer = Stopwatch()..start();
    double? result;
    try {
      final target = Target.startup().origin!.resolve('/probe');
      final request = await client
          .getUrl(target)
          .timeout(const Duration(seconds: 4));
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 4),
      );
      await response.drain<void>().timeout(const Duration(seconds: 4));
      if (response.statusCode == 204) result = timer.elapsedMicroseconds / 1000;
    } on Exception {
      // A failed probe is kept as a failure, never as zero latency.
    } finally {
      client.close(force: true);
    }
    if (!mounted || _client != client) return;
    setState(() {
      _client = null;
      _samples.insert(0, (time: DateTime.now(), latency: result));
      if (_samples.length > 24) _samples.removeLast();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _client?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final snapshot = widget.snapshot;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          strings.t('monitor'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 18),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(strings.t('monitorDescription')),
              const SizedBox(height: 10),
              if (snapshot != null &&
                  (snapshot.hasVpn || snapshot.tailscaleDetected))
                Text(
                  [
                    if (snapshot.hasVpn) strings.t('vpnActive'),
                    if (snapshot.tailscaleDetected) 'Tailscale',
                  ].join(' · '),
                ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  setState(() => _requested = !_requested);
                  _sync();
                },
                icon: Icon(
                  _requested
                      ? Icons.stop_rounded
                      : Icons.monitor_heart_outlined,
                ),
                label: Text(
                  strings.t(_requested ? 'stopMonitor' : 'startMonitor'),
                ),
              ),
            ],
          ),
        ),
        if (_samples.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              children: [
                for (final sample in _samples)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      MaterialLocalizations.of(context)
                          .formatTimeOfDay(TimeOfDay.fromDateTime(sample.time)),
                    ),
                    trailing: Text(
                      sample.latency == null
                          ? strings.t('probeFailed')
                          : '${sample.latency!.toStringAsFixed(1)} ms',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
