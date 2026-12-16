import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/route_insights.dart';
import '../services/route_diagnostics_service.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../widgets/netcare_widgets.dart';
import '../widgets/route_timeline.dart';

/// Which part of route diagnostics to show on its own, without the page's
/// own app bar.
enum RouteSection { trace, cdn }

class RouteDiagnosticsPage extends StatefulWidget {
  const RouteDiagnosticsPage({
    required this.strings,
    this.section,
    this.homeAsn,
    this.homeCountry,
    this.ownerLookup,
    super.key,
  });
  final AppStrings strings;

  /// Your own network's AS number and country code, to place CDN servers.
  final int? homeAsn;
  final String? homeCountry;

  /// Looks up who runs an address. Tests pass their own.
  final IpOwnerLookup? ownerLookup;

  /// When set, shows only this section, for use inside another page.
  final RouteSection? section;
  @override
  State<RouteDiagnosticsPage> createState() => _RouteDiagnosticsPageState();
}

class _RouteDiagnosticsPageState extends State<RouteDiagnosticsPage> {
  final _service = RouteDiagnosticsService();
  late final _owners = widget.ownerLookup ?? IpOwnerLookup();
  Map<String, IpOwner?> _hopOwners = const {};
  Map<String, IpOwner?> _providerOwners = const {};
  bool _lookingUp = false;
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
      _hopOwners = const {};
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
    setState(() {
      _checking = true;
      _providerOwners = const {};
    });
    final results = await _service.checkProviders();
    if (!mounted) return;
    setState(() => _providers = results);
    final owners = await _owners.lookupAll([
      for (final reading in results)
        if (reading.addresses.isNotEmpty) reading.addresses.first,
    ]);
    if (!mounted) return;
    setState(() {
      _providerOwners = owners;
      _checking = false;
    });
  }

  Future<void> _lookUpHops(List<TraceHop> hops) async {
    setState(() => _lookingUp = true);
    final owners = await _owners.lookupAll([
      for (final hop in hops)
        if (hopZone(hop.address) == HopZone.internet) hop.address!,
    ]);
    if (!mounted) return;
    setState(() {
      _hopOwners = owners;
      _lookingUp = false;
    });
  }

  String _fill(String key, Map<String, Object> values) => values.entries.fold(
    t(key),
    (text, entry) => text.replaceAll('{${entry.key}}', '${entry.value}'),
  );

  Widget _traceSummary(List<TraceHop> hops) {
    final answered = hops.where((hop) => hop.ms != null).toList();
    final jump = biggestJump(hops);
    final reached = answered.isEmpty ? null : answered.last;
    final silent = hops.where((hop) => hop.address == null).length;
    return Padding(
      padding: const EdgeInsets.only(top: NcSpace.md),
      child: NcGrid(
        minWidth: 130,
        children: [
          NcStat(
            label: t('hops'),
            value: '${hops.length}',
            caption: silent == 0
                ? null
                : _fill('silentHops', {'count': silent}),
            icon: Icons.route_rounded,
          ),
          NcStat(
            label: t('lastReply'),
            value: reached?.ms == null
                ? '–'
                : reached!.ms!.toStringAsFixed(reached.ms! < 10 ? 1 : 0),
            unit: 'ms',
            tone: NcTone.latency(reached?.ms, good: 40, fair: 120),
            icon: Icons.timer_outlined,
          ),
          NcStat(
            label: t('delayJump'),
            value: jump == null ? t('none') : _fill('atHop', {'hop': jump.hop}),
            caption: jump == null
                ? t('noDelayJump')
                : '+${jump.added.toStringAsFixed(0)} ms',
            tone: jump == null ? NcTone.good : NcTone.fair,
            icon: Icons.trending_up_rounded,
          ),
        ],
      ),
    );
  }

  /// The address box and the trace button: side by side on a wide screen,
  /// stacked on a phone.
  Widget _traceInput() {
    final field = TextField(
      controller: _destination,
      enabled: !_running,
      decoration: InputDecoration(labelText: t('traceHost')),
      onSubmitted: (_) {
        if (!_running) _trace();
      },
    );
    final button = FilledButton.icon(
      onPressed: _running ? _stop : _trace,
      icon: Icon(_running ? Icons.stop_rounded : Icons.play_arrow_rounded),
      label: Text(t(_running ? 'stopMonitor' : 'runTrace')),
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 560
          ? Row(
              children: [
                Expanded(child: field),
                const SizedBox(width: NcSpace.md),
                button,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                const SizedBox(height: NcSpace.md),
                NcActions(children: [button]),
              ],
            ),
    );
  }

  Widget _traceView() => ListView(
    padding: ncPagePadding(context),
    children: [
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NcCardHeader(
              title: t('routeTrace'),
              subtitle: t('traceDescription'),
              icon: Icons.alt_route_rounded,
              accent: NcAccent.tracker,
            ),
            const SizedBox(height: NcSpace.md),
            _traceInput(),
            if (_running) ...[
              const SizedBox(height: NcSpace.sm),
              const LinearProgressIndicator(),
            ],
            if (_traceError != null) ...[
              const SizedBox(height: NcSpace.md),
              NcNotice(
                text: t(_traceError!),
                icon: Icons.error_outline_rounded,
                tone: NcTone.poor,
              ),
            ],
          ],
        ),
      ),
      if (_hops.isEmpty && !_running && _traceError == null)
        NcEmptyState(message: t('traceEmpty'), icon: Icons.alt_route_rounded),
      ..._traceResult(),
    ],
  );

  List<Widget> _traceResult() {
    final hops = parseTrace(_hops);
    if (hops.isEmpty) {
      return [
        for (final hop in _hops)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SelectableText(hop),
          ),
      ];
    }
    final canLookUp =
        !_running &&
        _hopOwners.isEmpty &&
        hops.any((hop) => hopZone(hop.address) == HopZone.internet);
    return [
      if (!_running) _traceSummary(hops),
      const SizedBox(height: NcSpace.md),
      NcCard(
        accent: NcAccent.tracker.color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NcSectionLabel(t('routePath')),
            const SizedBox(height: NcSpace.sm),
            RouteTimeline(
              t: t,
              hops: hops,
              owners: _hopOwners,
              running: _running,
            ),
            if (canLookUp) ...[
              const SizedBox(height: NcSpace.md),
              NcActions(
                children: [
                  OutlinedButton.icon(
                    onPressed: _lookingUp ? null : () => _lookUpHops(hops),
                    icon: const Icon(Icons.travel_explore_rounded),
                    label: Text(t(_lookingUp ? 'checking' : 'lookUpHopOwners')),
                  ),
                ],
              ),
              const SizedBox(height: NcSpace.xs),
              Text(
                t('lookUpHopOwnersHint'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _placeSummary(List<ProviderReading> readings) {
    final places = [
      for (final reading in readings)
        serverPlace(
          owner: reading.addresses.isEmpty
              ? null
              : _providerOwners[reading.addresses.first],
          homeAsn: widget.homeAsn,
          homeCountry: widget.homeCountry,
        ),
    ];
    int count(ServerPlace place) => places.where((p) => p == place).length;
    return Padding(
      padding: const EdgeInsets.only(top: NcSpace.md),
      child: NcGrid(
        minWidth: 110,
        children: [
          NcStat(
            label: t('placeInsideIsp'),
            value: '${count(ServerPlace.insideIsp)}',
            tone: NcTone.good,
            icon: Icons.home_work_rounded,
          ),
          NcStat(
            label: t('placeInCountry'),
            value: '${count(ServerPlace.inCountry)}',
            tone: NcTone.good,
            icon: Icons.flag_rounded,
          ),
          NcStat(
            label: t('placeAbroad'),
            value: '${count(ServerPlace.abroad)}',
            tone: count(ServerPlace.abroad) == 0 ? NcTone.good : NcTone.fair,
            icon: Icons.public_rounded,
          ),
        ],
      ),
    );
  }

  Widget _cdnView() => ListView(
    padding: ncPagePadding(context),
    children: [
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NcCardHeader(
              title: t('cdnTitle'),
              subtitle: t('cdnDescription'),
              icon: Icons.dns_rounded,
              accent: NcAccent.tracker,
            ),
            const SizedBox(height: NcSpace.md),
            NcActions(
              children: [
                FilledButton.icon(
                  onPressed: _checking ? null : _checkProviders,
                  icon: const Icon(Icons.travel_explore_rounded),
                  label: Text(t(_checking ? 'checking' : 'checkProviders')),
                ),
              ],
            ),
            if (_checking) ...[
              const SizedBox(height: NcSpace.sm),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      if (_providers == null && !_checking)
        NcEmptyState(message: t('cdnEmpty'), icon: Icons.dns_rounded),
      if (_providers case final readings? when _providerOwners.isNotEmpty)
        _placeSummary(readings),
      for (final reading in _providers ?? const <ProviderReading>[])
        _ProviderTile(
          reading: reading,
          strings: widget.strings,
          owner: reading.addresses.isEmpty
              ? null
              : _providerOwners[reading.addresses.first],
          place: serverPlace(
            owner: reading.addresses.isEmpty
                ? null
                : _providerOwners[reading.addresses.first],
            homeAsn: widget.homeAsn,
            homeCountry: widget.homeCountry,
          ),
        ),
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
  const _ProviderTile({
    required this.reading,
    required this.strings,
    required this.owner,
    required this.place,
  });

  final ProviderReading reading;
  final AppStrings strings;
  final IpOwner? owner;
  final ServerPlace place;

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
                  if (place != ServerPlace.unknown || owner != null) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: NcSpace.xs,
                      runSpacing: NcSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (place != ServerPlace.unknown)
                          NcTag(
                            switch (place) {
                              ServerPlace.insideIsp => strings.t(
                                'placeInsideIsp',
                              ),
                              ServerPlace.inCountry => strings.t(
                                'placeInCountry',
                              ),
                              _ =>
                                '${strings.t('placeAbroad')}'
                                    '${owner?.countryCode == null ? '' : ' · ${owner!.countryCode}'}',
                            },
                            color: place == ServerPlace.abroad
                                ? NcPalette.amber
                                : NcPalette.good,
                          ),
                        if (owner?.organization case final organization?)
                          Text(
                            organization,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ],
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
