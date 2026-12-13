import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../services/route_diagnostics_service.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../widgets/netcare_widgets.dart';

/// Which part of route diagnostics to show on its own, without the page's
/// own app bar.
enum RouteSection { trace, cdn }

class RouteDiagnosticsPage extends StatefulWidget {
  const RouteDiagnosticsPage({required this.strings, this.section, super.key});
  final AppStrings strings;

  /// When set, shows only this section, for use inside another page.
  final RouteSection? section;
  @override
  State<RouteDiagnosticsPage> createState() => _RouteDiagnosticsPageState();
}

class _RouteDiagnosticsPageState extends State<RouteDiagnosticsPage> {
  final _service = RouteDiagnosticsService();
  final _destination = TextEditingController();
  final _hops = <String>[];
  List<ProviderReading>? _providers;
  String? _traceError;
  bool _running = false;
  bool _checking = false;
  int _run = 0;

  String t(String key) => widget.strings.t(key);

  @override
  void dispose() {
    _service.cancelRoute();
    _destination.dispose();
    super.dispose();
  }

  void _stop() {
    _run++;
    _service.cancelRoute();
    setState(() => _running = false);
  }

  Future<void> _trace() async {
    final host = _destination.text.trim();
    if (!RouteDiagnosticsService.validDestination(host)) {
      setState(() => _traceError = 'invalidTraceHost');
      return;
    }
    final run = ++_run;
    setState(() {
      _running = true;
      _traceError = null;
      _hops.clear();
    });
    try {
      final result = await _service.trace(
        host,
        onHop: (hop) {
          if (mounted && _run == run) setState(() => _hops.add(hop));
        },
      );
      if (mounted && _run == run) {
        setState(() {
          if (_hops.isEmpty && result.trim().isNotEmpty) _hops.add(result);
          if (_hops.isEmpty) _traceError = 'traceUnavailable';
        });
      }
    } on Exception {
      if (mounted && _run == run)
        setState(() => _traceError = 'traceUnavailable');
    } finally {
      if (mounted && _run == run) setState(() => _running = false);
    }
  }

  Future<void> _checkProviders() async {
    if (_checking) return;
    setState(() => _checking = true);
    final results = await _service.checkProviders();
    if (!mounted) return;
    setState(() {
      _providers = results;
      _checking = false;
    });
  }

  Widget _traceView() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
    children: [
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('traceDescription')),
            const SizedBox(height: 10),
            TextField(
              controller: _destination,
              enabled: !_running,
              decoration: InputDecoration(labelText: t('traceHost')),
              onSubmitted: (_) {
                if (!_running) _trace();
              },
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _running ? _stop : _trace,
              child: Text(t(_running ? 'stopMonitor' : 'runTrace')),
            ),
            if (_running) const LinearProgressIndicator(),
            if (_traceError != null) Text(t(_traceError!)),
            for (final hop in _hops)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SelectableText(hop),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _cdnView() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
    children: [
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('cdnDescription')),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _checking ? null : _checkProviders,
              child: Text(t(_checking ? 'checking' : 'checkProviders')),
            ),
          ],
        ),
      ),
      for (final reading in _providers ?? const <ProviderReading>[])
        _ProviderTile(reading: reading, strings: widget.strings),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    if (section != null) {
      return section == RouteSection.trace ? _traceView() : _cdnView();
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('routeAndCdn')),
          bottom: TabBar(
            tabs: [
              Tab(text: t('routeTrace')),
              const Tab(text: 'CDN'),
            ],
          ),
        ),
        body: TabBarView(children: [_traceView(), _cdnView()]),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.reading, required this.strings});

  final ProviderReading reading;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final latency = reading.latencyMs;
    final tone = NcTone.latency(latency, good: 40, fair: 120);
    return Padding(
      padding: const EdgeInsets.only(top: NcSpace.md),
      child: NcCard(
        accent: tone.color,
        padding: const EdgeInsets.all(NcSpace.lg),
        child: Row(
          children: [
            NcPulseDot(color: tone.color),
            const SizedBox(width: NcSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reading.endpoint.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    reading.addresses.isEmpty
                        ? '${reading.endpoint.host} · ${strings.t('notReported')}'
                        : '${reading.endpoint.host} · ${reading.addresses.first}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: NcSpace.sm),
            Text(
              latency == null
                  ? strings.t('probeFailed')
                  : '${latency.toStringAsFixed(1)} ms',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: tone.color, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}
