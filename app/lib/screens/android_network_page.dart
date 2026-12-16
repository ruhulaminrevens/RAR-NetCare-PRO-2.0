import 'dart:async';
import 'dart:collection' show IterableExtensions;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/channel_planner.dart';
import '../core/router_advice.dart';
import '../core/signal_insights.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/network_profile.dart';
import '../widgets/access_point_list.dart';
import '../widgets/netcare_widgets.dart';
import '../widgets/channel_map.dart';
import '../widgets/reading_trend.dart';
import '../widgets/router_guide.dart';
import '../widgets/signal_hero.dart';

typedef _Fields = Map<String, Object?>;

/// The parts of the Android network page.
enum AndroidNetworkSection { wifi, nearby, mobile, devices }

class AndroidNetworkPage extends StatefulWidget {
  const AndroidNetworkPage({
    required this.strings,
    required this.onOpenSpeedTest,
    this.sections = AndroidNetworkSection.values,
    this.embedded = false,
    this.networkSnapshot,
    this.onRefreshNetwork,
    this.radio,
    super.key,
  });

  /// Answers the diagnostics calls in place of the Android channel, as
  /// `netsh` does for the Nearby screen on Windows.
  final Future<Object?> Function(String method, [Object? arguments])? radio;

  final AppStrings strings;
  final VoidCallback onOpenSpeedTest;

  /// The app-wide network check, for router advice on the Wi-Fi section.
  final NetworkSnapshot? networkSnapshot;
  final Future<void> Function()? onRefreshNetwork;

  /// Which sections to show, in order.
  final List<AndroidNetworkSection> sections;

  /// Leaves out the page's own app bar, for use inside a tab of the shell.
  final bool embedded;

  @override
  State<AndroidNetworkPage> createState() => _AndroidNetworkPageState();
}

class _AndroidNetworkPageState extends State<AndroidNetworkPage>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('netcare/android_diagnostics');

  _Fields? _snapshot;
  _Fields? _scan;
  bool _busy = false;
  bool _scanBusy = false;
  bool _error = false;
  String _band = 'all';
  Timer? _signalTimer;
  Timer? _signalEnd;
  bool _readingSignal = false;
  final _wifiTrend = <double?>[];
  final _cellTrend = <double?>[];
  String? _wifiIdentity;
  String? _cellIdentity;
  bool _bluetooth = false;
  bool _discovering = false;
  _Fields? _deviceScan;

  String t(String key) => widget.strings.t(key);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    _signalTimer?.cancel();
    _signalEnd?.cancel();
    if (_discovering) unawaited(_stopDevices());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else {
      _stopSignalSample();
      if (_discovering) unawaited(_stopDevices());
    }
  }

  Future<Object?> _call(String method, [Object? arguments]) {
    final radio = widget.radio;
    return radio != null
        ? radio(method, arguments)
        : _channel.invokeMethod<Object?>(method, arguments);
  }

  Future<_Fields> _read(String method, [Object? arguments]) async {
    final value = await _call(method, arguments);
    return value is Map ? Map<String, Object?>.from(value) : {};
  }

  Future<void> _refresh([String? permission]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      if (permission != null) await _call(permission);
      final snapshot = await _read('snapshot');
      final scan = _scan != null && !_scanBusy ? await _read('nearby') : null;
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        if (scan != null && !_scanBusy) _scan = scan;
      });
    } on Exception {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scanNetworks() async {
    if (_scanBusy) return;
    setState(() {
      _scanBusy = true;
      _error = false;
    });
    try {
      final scan = await _read('nearby', {'refresh': true});
      if (mounted) setState(() => _scan = scan);
    } on Exception {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _scanBusy = false);
    }
  }

  Future<void> _openSettings(String method) async {
    try {
      final opened = await _call(method);
      if (opened == true || !mounted) return;
    } on Exception {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('androidDiagnosticsUnavailable'))));
  }

  Future<void> _stopDevices() async {
    try {
      await _call('stopDeviceScan');
    } on Exception {
      // The scan also stops when the Android host is destroyed.
    }
  }

  Future<void> _scanDevices() async {
    if (_discovering) return;
    setState(() {
      _discovering = true;
      _deviceScan = null;
    });
    try {
      final scan = await _read('scanDevices', {
        'bluetooth': _bluetooth,
      }).timeout(const Duration(seconds: 12));
      if (mounted) setState(() => _deviceScan = scan);
    } on Exception {
      if (mounted) setState(() => _deviceScan = {'state': 'deviceScanFailed'});
      await _stopDevices();
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  Widget _devicesPage() {
    final entries = _list(_deviceScan?['entries']);
    final state = _deviceScan?['state'] as String?;
    return _page(const PageStorageKey('androidDevices'), [
      _section(t('deviceDiscovery'), [
        Wrap(
          spacing: 8,
          children: [
            for (final mode in [false, true])
              ChoiceChip(
                label: Text(t(mode ? 'bluetoothDevices' : 'localServices')),
                selected: mode == _bluetooth,
                onSelected: _discovering
                    ? null
                    : (_) => setState(() {
                        _bluetooth = mode;
                        _deviceScan = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(t(_bluetooth ? 'bleDiscoveryHint' : 'lanDiscoveryHint')),
        const SizedBox(height: 10),
        NcActions(
          children: [
            FilledButton.icon(
              onPressed: _discovering ? _stopDevices : _scanDevices,
              icon: Icon(_discovering ? Icons.stop : Icons.search),
              label: Text(t(_discovering ? 'stopMonitor' : 'findDevices')),
            ),
          ],
        ),
        if (_discovering) const LinearProgressIndicator(),
        if (state == 'devicePermissionRequired')
          _permissionPrompt(
            description: 'blePermissionPurpose',
            label: 'allowDeviceDiscovery',
            request: 'requestBluetooth',
          )
        else if (state != null)
          Text(
            t(
              state == 'devicesFinished' && entries.isEmpty
                  ? 'noDiscoveredDevices'
                  : state,
            ),
          ),
        for (final entry in entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(entry['name'] as String? ?? t('unknown')),
            subtitle: Text(entry['detail'] as String? ?? ''),
            trailing: entry['rssi'] == null
                ? null
                : Text('${entry['rssi']} dBm'),
          ),
      ], icon: Icons.devices_other_rounded),
    ]);
  }

  _Fields _map(Object? value) =>
      value is Map ? Map<String, Object?>.from(value) : {};

  List<_Fields> _list(Object? value) =>
      value is List ? value.whereType<Map>().map(_map).toList() : [];

  _Fields _servingCell(List<_Fields> cells) =>
      cells.where((cell) => cell['primary'] == true).firstOrNull ??
      cells.where((cell) => cell['registered'] == true).firstOrNull ??
      {};

  void _startSignalSample() {
    setState(() {
      _wifiTrend.clear();
      _cellTrend.clear();
      _wifiIdentity = null;
      _cellIdentity = null;
      _signalTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _captureSignal(),
      );
      _signalEnd = Timer(const Duration(seconds: 60), _stopSignalSample);
    });
    unawaited(_captureSignal());
  }

  void _stopSignalSample() {
    if (_signalTimer == null) return;
    _signalTimer?.cancel();
    _signalEnd?.cancel();
    setState(() => _signalTimer = null);
  }

  Future<void> _captureSignal() async {
    if (_runningCaptureUnavailable) return;
    final session = _signalTimer;
    _readingSignal = true;
    try {
      final update = await _read('snapshot')
          .timeout(const Duration(seconds: 4));
      if (!mounted || _signalTimer != session) return;
      final wifi = _map(update['wifi']);
      final wifiId = wifi.isEmpty
          ? null
          : "${wifi['ssid']}:${wifi['frequency']}";
      final cell = _servingCell(_list(update['cells']));
      final cellId = cell.isEmpty
          ? null
          : "${cell['radio']}:${cell['cellId']}:${cell['pci']}:${cell['channel']}";
      setState(() {
        _snapshot = update;
        if (wifiId != _wifiIdentity) _wifiTrend.clear();
        if (cellId != _cellIdentity) _cellTrend.clear();
        _wifiIdentity = wifiId;
        _cellIdentity = cellId;
        _wifiTrend.add((wifi['rssi'] as num?)?.toDouble());
        _cellTrend.add((cell['rsrp'] as num?)?.toDouble());
      });
    } on Exception {
      if (mounted && _signalTimer == session) setState(() => _error = true);
    } finally {
      _readingSignal = false;
    }
  }

  bool get _runningCaptureUnavailable =>
      _readingSignal || _busy || _signalTimer == null;

  Widget _signalHistory(
    List<double?> values,
    String metric,
  ) => _section(t('signalHistory'), [
    Text(
      '${t(metric)} · ${values.whereType<double>().length} ${t('signalSamples')}',
    ),
    ReadingTrend(
      values: List.unmodifiable(values),
      label: t(metric),
      height: 58,
    ),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton(
        onPressed: _signalTimer != null
            ? _stopSignalSample
            : _startSignalSample,
        child: Text(
          t(_signalTimer == null ? 'sampleSignal' : 'stopSignalSample'),
        ),
      ),
    ),
  ], icon: Icons.show_chart_rounded);

  String _display(Object? value, [String unit = '']) {
    if (value == null) return t('notReported');
    if (value is bool) return t(value ? 'on' : 'off');
    if (value is List) {
      return value.isEmpty ? t('notReported') : value.join(', ');
    }
    final text = value.toString();
    return text.isEmpty ? t('notReported') : '$text$unit';
  }

  String? _label(Object? key) => key is String ? t(key) : null;

  int? _int(Object? value) => value is num ? value.round() : null;

  String _radioName(String radio) => switch (radio) {
    'NR' => '5G',
    'LTE' => '4G',
    'WCDMA' || 'TDSCDMA' => '3G',
    'GSM' || 'CDMA' => '2G',
    _ => radio,
  };

  Widget _row(String label, Object? value, [String unit = '']) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(t(label))),
        const SizedBox(width: 12),
        Expanded(
          child: SelectableText(
            _display(value, unit),
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  /// The page's first card carries the refresh button when this page is
  /// embedded as a single section, so the page needs no separate title row.
  bool _firstSection = true;

  Widget _section(
    String title,
    List<Widget> children, {
    IconData icon = Icons.lan_outlined,
  }) {
    final trailing =
        _firstSection && widget.embedded && widget.sections.length == 1
        ? _refreshButton()
        : null;
    _firstSection = false;
    return Padding(
      padding: const EdgeInsets.only(bottom: NcSpace.gap),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NcCardHeader(
              title: title,
              icon: icon,
              accent: _accent,
              trailing: trailing,
            ),
            const SizedBox(height: NcSpace.sm),
            ...children,
          ],
        ),
      ),
    );
  }

  NcAccent get _accent => switch (widget.sections.first) {
    AndroidNetworkSection.nearby => NcAccent.nearby,
    AndroidNetworkSection.devices => NcAccent.tracker,
    _ => NcAccent.wifi,
  };

  Widget _page(PageStorageKey<String> key, List<Widget> children) =>
      ListView(key: key, padding: ncPagePadding(context), children: children);

  Widget _sectionPage(AndroidNetworkSection section) {
    _firstSection = true;
    return switch (section) {
      AndroidNetworkSection.wifi => _wifiPage(),
      AndroidNetworkSection.nearby => _nearbyPage(),
      AndroidNetworkSection.mobile => _mobilePage(),
      AndroidNetworkSection.devices => _devicesPage(),
    };
  }

  Widget _permissionPrompt({
    required String description,
    required String label,
    required String request,
    String settings = 'openAppSettings',
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(t(description)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: _busy ? null : () => _refresh(request),
            child: Text(t(label)),
          ),
          TextButton(
            onPressed: () => _openSettings(settings),
            child: Text(t('openSettings')),
          ),
        ],
      ),
    ],
  );

  Widget? _locationPrompt() {
    if (_snapshot == null) return null;
    if (_snapshot!['location'] != true) {
      return _permissionPrompt(
        description: 'radioLocationPurpose',
        label: 'allowPreciseLocation',
        request: 'requestLocation',
      );
    }
    if (_snapshot!['locationOn'] != true) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('locationOff')),
          TextButton(
            onPressed: () => _openSettings('openLocationSettings'),
            child: Text(t('openSettings')),
          ),
        ],
      );
    }
    return null;
  }

  Widget _wifiPage() {
    final wifi = _map(_snapshot?['wifi']);
    final internet = _map(_snapshot?['internet']);
    final frequency = wifi['frequency'] as int?;
    final channel = wifiChannel(frequency);
    final band = wifiBand(frequency);
    final locationPrompt = _locationPrompt();
    final rssi = _int(wifi['rssi']);
    final insight = WifiInsight.of(
      rssi: rssi,
      linkMbps: _int(wifi['phy']),
      frequencyMhz: frequency,
    );
    return _page(const PageStorageKey('androidWifi'), [
      if (wifi.isNotEmpty)
        SignalHeroCard(
          t: t,
          accent: NcAccent.wifi,
          icon: Icons.wifi_rounded,
          title: (wifi['ssid'] as String?) ?? t('wifi'),
          level: insight.level,
          reading: rssi,
          unit: 'dBm',
          distanceLabel: t('routerDistance'),
          distance: insight.distance,
          distanceHint: t('routerDistanceHint'),
          useCases: insight.useCases,
          problems: insight.problems,
        ),
      _section(t('wifiLink'), [
        if (wifi.isEmpty)
          Text(
            t(_snapshot?['wifiOn'] == true ? 'wifiDisconnected' : 'radioOff'),
          )
        else ...[
          _row('wifiName', wifi['ssid']),
          if (locationPrompt != null) locationPrompt,
          _row('wifiBand', band),
          _row('wifiChannel', channel),
          _row('frequency', frequency, ' MHz'),
          _row('signalStrength', wifi['rssi'], ' dBm'),
          _row('wifiLinkRate', wifi['phy'], ' Mbps'),
          _row('wifiRxRate', wifi['rxPhy'], ' Mbps'),
          _row('wifiTxRate', wifi['txPhy'], ' Mbps'),
          Text(t('wifiLinkRateHint')),
        ],
      ], icon: Icons.wifi_rounded),
      if (wifi.isNotEmpty) _signalHistory(_wifiTrend, 'signalStrength'),
      if (internet['transport'] == 'wifi')
        _section(t('networkDetails'), [
          _row('localIp', internet['addresses']),
          _row('gateway', internet['gateway']),
          _row('dns', internet['dns']),
        ], icon: Icons.lan_outlined),
      if (wifi.isNotEmpty && widget.onRefreshNetwork != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _routerGuide(frequency, rssi, internet['gateway']),
        ),
    ]);
  }

  Widget _routerGuide(int? frequency, int? rssi, Object? gateway) {
    final network = widget.networkSnapshot;
    final band = wifiBand(frequency);
    final channel = wifiChannel(frequency);
    ChannelAdvice? advice;
    final networks = _list(_scan?['networks']);
    if (band != null && channel != null && networks.isNotEmpty) {
      advice = planChannels(band, [
        for (final ap in networks)
          if (wifiBand(ap['frequency'] as int?) == band)
            if (wifiChannel(ap['frequency'] as int?) case final apChannel?)
              if (ap['rssi'] case final num apRssi)
                ChannelSignal(
                  channel: apChannel,
                  rssi: apRssi.round(),
                  connected: ap['role'] == 'connected',
                ),
      ], currentChannel: channel);
    }
    final gatewayText = gateway is String && gateway.trim().isNotEmpty
        ? gateway.trim()
        : network?.gateway;
    return RouterGuideCard(
      strings: widget.strings,
      gateway: gatewayText,
      routerName: network?.routerName,
      tpLink: network?.routerIsTpLink ?? false,
      facts: RouterFacts(
        onWifi: true,
        band: band,
        channel: channel,
        rssi: rssi,
        channelAdvice: advice,
        hasIpv6: network?.hasGlobalIpv6 ?? false,
        ipAccess: network?.ipAccessType,
        ipStability: network?.ipStability,
        dnsMs: network?.dnsLatencyMs,
      ),
      onAnalyze: () async {
        await Future.wait([
          widget.onRefreshNetwork!(),
          _refresh(),
          if (_locationPrompt() == null) _scanNetworks(),
        ]);
      },
    );
  }

  Widget _nearbyPage() {
    final locationPrompt = _locationPrompt();
    final scan = _scan;
    final networks = _list(scan?['networks']);
    final filtered = networks
        .where(
          (entry) =>
              _band == 'all' || wifiBand(entry['frequency'] as int?) == _band,
        )
        .toList();
    final currentChannel = wifiChannel(scan?['frequency'] as int?);
    final wifiOn = _snapshot?['wifiOn'] == true;
    return _page(const PageStorageKey('androidNearby'), [
      _section(t('nearbyNetworks'), [
        if (!wifiOn)
          NcEmptyState(
            icon: Icons.wifi_off_rounded,
            message: t(
              _snapshot?['noAdapter'] == true ? 'noWifiAdapter' : 'radioOff',
            ),
            action: Wrap(
              alignment: WrapAlignment.center,
              spacing: NcSpace.sm,
              runSpacing: NcSpace.sm,
              children: [
                FilledButton.icon(
                  key: const ValueKey('turnOnWifi'),
                  onPressed: () => _openSettings(
                    _snapshot?['noAdapter'] == true
                        ? 'openNetworkSettings'
                        : 'openWifiSettings',
                  ),
                  icon: const Icon(Icons.wifi_rounded),
                  label: Text(
                    t(
                      _snapshot?['noAdapter'] == true
                          ? 'openNetworkSettingsAction'
                          : 'turnOnWifi',
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _refresh(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(t('checkAgain')),
                ),
              ],
            ),
          )
        else if (locationPrompt != null)
          locationPrompt
        else ...[
          Text(t('scanHint')),
          const SizedBox(height: 12),
          NcActions(
            children: [
              FilledButton.icon(
                onPressed: _scanBusy ? null : _scanNetworks,
                icon: const Icon(Icons.wifi_find),
                label: Text(t(_scanBusy ? 'checking' : 'scanNow')),
              ),
            ],
          ),
          if (scan?['state'] == 'cached') ...[
            const SizedBox(height: 8),
            Text(t('cachedScan')),
          ],
          if (scan?['state'] == 'fresh') ...[
            const SizedBox(height: 8),
            Text(t('freshScan')),
          ],
          if (currentChannel != null) ...[
            _row('connectedChannel', currentChannel),
            if (scan?['widthKnown'] != true) Text(t('scanWidthUnknown')),
          ],
        ],
      ], icon: Icons.wifi_find_rounded),
      if (wifiOn && locationPrompt == null && networks.isNotEmpty)
        _channelPlan(networks, scan?['frequency'] as int?),
      if (wifiOn && locationPrompt == null && networks.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: AccessPointList(
            t: t,
            band: _band,
            onBand: (band) => setState(() => _band = band),
            showSameChannel: currentChannel != null,
            showOverlap: currentChannel != null && scan?['widthKnown'] == true,
            insights: filtered.isEmpty ? null : _channelHealth(filtered),
            points: [
              for (final ap in networks)
                AccessPoint(
                  ssid: ap['ssid'] as String?,
                  rssi: (ap['rssi'] as num?)?.round(),
                  frequency: ap['frequency'] as int?,
                  role: ap['role'] as String?,
                  ageSeconds: (ap['ageSeconds'] as num?)?.round(),
                ),
            ],
          ),
        )
      else if (wifiOn && locationPrompt == null && scan != null && !_scanBusy)
        Text(t('noAccessPoints')),
    ]);
  }

  Widget _channelPlan(List<_Fields> networks, int? connectedFrequency) {
    final connectedBand = wifiBand(connectedFrequency);
    final band = _band != 'all' ? _band : connectedBand ?? '2.4 GHz';
    final signals = [
      for (final ap in networks)
        if (wifiBand(ap['frequency'] as int?) == band)
          if (wifiChannel(ap['frequency'] as int?) case final channel?)
            if (ap['rssi'] case final num rssi)
              ChannelSignal(
                channel: channel,
                rssi: rssi.round(),
                label: ap['ssid'] as String?,
                connected: ap['role'] == 'connected',
              ),
    ];
    final currentChannel = connectedBand == band
        ? wifiChannel(connectedFrequency)
        : null;
    final advice = planChannels(band, signals, currentChannel: currentChannel);
    String fill(String key, Map<String, Object> values) => values.entries.fold(
      t(key),
      (text, entry) => text.replaceAll('{${entry.key}}', '${entry.value}'),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: NcCard(
        accent: NcAccent.nearby.color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const NcIconBadge(
                  icon: Icons.ssid_chart_rounded,
                  accent: NcAccent.nearby,
                ),
                const SizedBox(width: NcSpace.md),
                Expanded(
                  child: Text(
                    '${t('channelMap')} · $band',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: NcSpace.md),
            if (signals.isEmpty)
              Text(t('noneInBand'))
            else ...[
              ChannelMap(
                band: band,
                signals: signals,
                bestChannel: advice?.best.channel,
                hiddenLabel: t('hiddenNetwork'),
                bestLabel: t('bestChannelShort'),
              ),
              Text(
                t('channelMapHint'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (advice != null) ...[
              const SizedBox(height: NcSpace.md),
              _ChannelTip(
                good: advice.current != null && !advice.shouldMove,
                title: advice.shouldMove
                    ? fill('channelTipMove', {'best': advice.best.channel})
                    : advice.current != null
                    ? t('channelTipStay')
                    : fill('channelTipQuietest', {
                        'band': band,
                        'best': advice.best.channel,
                      }),
                body: advice.shouldMove
                    ? fill('channelTipMoveBody', {
                        'current': advice.current!.channel,
                        'currentCount': advice.current!.networks,
                        'best': advice.best.channel,
                        'bestCount': advice.best.networks,
                      })
                    : advice.current != null
                    ? fill('channelTipStayBody', {
                        'current': advice.current!.channel,
                      })
                    : t('channelTipQuietestBody'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _channelHealth(List<_Fields> networks) {
    final counts = <int, int>{};
    for (final network in networks) {
      final frequency = network['frequency'] as int?;
      if (wifiChannel(frequency) == null) continue;
      counts.update(frequency!, (count) => count + 1, ifAbsent: () => 1);
    }
    final byCount = counts.entries.toList()
      ..sort((a, b) {
        final order = b.value.compareTo(a.value);
        return order == 0 ? a.key.compareTo(b.key) : order;
      });
    if (byCount.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      // Its own storage key, so its open state doesn't clash with the
      // list's scroll position in the same page storage slot.
      key: const PageStorageKey('channelHealth'),
      tilePadding: EdgeInsets.zero,
      title: Text(t('channelHealth')),
      children: [
        Text(t('channelHealthHint')),
        const SizedBox(height: 8),
        for (final entry in byCount)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    "${wifiBand(entry.key)} · ${t('wifiChannel')} ${wifiChannel(entry.key)}",
                  ),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: entry.value / byCount.first.value,
                    semanticsLabel:
                        "${t('wifiChannel')} ${wifiChannel(entry.key)}",
                    semanticsValue: '${entry.value}',
                  ),
                ),
                const SizedBox(width: 10),
                Text('${entry.value}'),
              ],
            ),
          ),
      ],
    );
  }

  Widget _mobilePage() {
    final phone = _map(_snapshot?['phone']);
    final internet = _map(_snapshot?['internet']);
    final cells = _list(_snapshot?['cells']);
    final cell = _servingCell(cells);
    final subscriptions = _list(phone['subscriptions']);
    final locationPrompt = _locationPrompt();
    final hasRadio = _snapshot?['hasRadio'] == true;
    final rsrp = _int(cell['rsrp']);
    final insight = CellInsight.of(
      radio: cell['radio'] as String?,
      rsrp: rsrp,
      rsrq: _int(cell['rsrq']),
      sinr: _int(cell['sinr']),
      timingAdvance: _int(cell['timingAdvance']),
    );
    return _page(const PageStorageKey('androidMobile'), [
      if (hasRadio && cell.isNotEmpty)
        SignalHeroCard(
          t: t,
          accent: NcAccent.home,
          icon: Icons.cell_tower_rounded,
          title: [
            (phone['carrier'] as String?) ?? t('mobileData'),
            if (cell['radio'] is String) _radioName(cell['radio'] as String),
          ].join(' · '),
          level: insight.level,
          reading: rsrp,
          unit: 'dBm RSRP',
          distanceLabel: t('towerDistance'),
          distance: insight.towerDistance,
          distanceHint: t('towerDistanceHint'),
          problems: insight.problems,
          footer: subscriptions.length > 1
              ? SimCards(t: t, sims: subscriptions)
              : null,
        ),
      _section((phone['carrier'] as String?) ?? t('mobileData'), [
        if (!hasRadio) Text(t('noCellRadio')),
        if (hasRadio && _snapshot?['phonePermission'] != true)
          _permissionPrompt(
            description: 'phonePermissionPurpose',
            label: 'allowPhoneState',
            request: 'requestPhone',
          ),
        _row('radioType', phone['radioType']),
        _row('dataConnection', _label(phone['dataState'])),
        _row('mobileData', phone['dataEnabled']),
        _row('roaming', phone['roaming']),
        if (phone['dataEnabled'] == false)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => _openSettings('openNetworkSettings'),
              child: Text(t('openNetworkSettings')),
            ),
          ),
      ], icon: Icons.sim_card_outlined),
      if (hasRadio)
        _section(t('cellSignal'), [
          if (locationPrompt != null) locationPrompt,
          if (cell.isEmpty)
            Text(t('noCellInformation'))
          else ...[
            Text(t('cellScope')),
            _row('radioType', cell['radio']),
            _row('rsrp', cell['rsrp'], ' dBm'),
            _row('rsrq', cell['rsrq'], ' dB'),
            _row('sinr', cell['sinr'], ' dB'),
            _row('rssi', cell['rssi'], ' dBm'),
            _row('sampleAge', _seconds(cell['ageMs']), ' s'),
          ],
        ], icon: Icons.signal_cellular_alt_rounded),
      if (cell.isNotEmpty) _signalHistory(_cellTrend, 'rsrp'),
      if (cell.isNotEmpty || cells.isNotEmpty)
        _section(t('cellDetails'), [
          if (cell.isNotEmpty) ...[
            _row('cellId', cell['cellId']),
            if (cell['radio'] == 'LTE') ...[
              _row('enb', cell['enb']),
              _row('sector', cell['sector']),
              _row('timingAdvance', cell['timingAdvance']),
              _row('cellBandwidth', cell['bandwidthKHz'], ' kHz'),
            ],
            _row('pci', cell['pci']),
            _row('tac', cell['tac']),
            _row(cell['radio'] == 'NR' ? 'nrarfcn' : 'earfcn', cell['channel']),
            _row('wifiBand', cell['bands']),
          ],
          for (final entry in cells.where((entry) => entry != cell))
            _row(
              entry['registered'] == true ? 'registeredCell' : 'observedCell',
              "${entry['radio']} · PCI ${_display(entry['pci'])} · ${_display(entry['rsrp'], ' dBm')}",
            ),
        ], icon: Icons.cell_tower_rounded),
      _section(t('activeInternet'), [
        _row('connection', _label(internet['transport']) ?? t('noConnection')),
        _row('internetStatus', _label(internet['status'])),
        _row('downlinkEstimate', _mbps(internet['downKbps']), ' Mbps'),
        _row('uplinkEstimate', _mbps(internet['upKbps']), ' Mbps'),
        Text(t('osEstimateHint')),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            onPressed: widget.onOpenSpeedTest,
            child: Text(t('openSpeedTest')),
          ),
        ),
      ], icon: Icons.public_rounded),
      _section(t('phoneSettings'), [
        _row('airplaneMode', phone['airplane']),
        _row('dataSaver', phone['dataSaver']),
        _row('batterySaver', phone['batterySaver']),
        if (hasRadio && _snapshot?['phonePermission'] == true) ...[
          if (subscriptions.isEmpty) Text(t('noSimInformation')),
          for (final sim in subscriptions)
            _row(
              sim['data'] == true ? 'dataSim' : 'sim',
              [
                if (sim['slot'] != null) '#${sim['slot']}',
                if (sim['carrier'] != null) sim['carrier'],
                if (sim['mcc'] != null) 'MCC ${sim['mcc']}',
                if (sim['mnc'] != null) 'MNC ${sim['mnc']}',
              ].join(' · '),
            ),
        ],
      ], icon: Icons.settings_rounded),
    ]);
  }

  String _sectionLabel(AndroidNetworkSection section) => switch (section) {
    AndroidNetworkSection.wifi => t('wifi'),
    AndroidNetworkSection.nearby => t('nearbyNetworks'),
    AndroidNetworkSection.mobile => t('mobileData'),
    AndroidNetworkSection.devices => t('deviceDiscovery'),
  };

  Widget _body() {
    final sections = widget.sections;
    return Column(
      children: [
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        if (_error)
          Padding(
            padding: EdgeInsets.fromLTRB(
              ncPageInset(context),
              NcSpace.sm,
              ncPageInset(context),
              0,
            ),
            child: NcNotice(
              text: t('androidDiagnosticsUnavailable'),
              icon: Icons.error_outline_rounded,
              tone: NcTone.fair,
              action: TextButton(
                onPressed: _busy ? null : () => _refresh(),
                child: Text(t('refresh')),
              ),
            ),
          ),
        if (_snapshot == null && _busy && !_error)
          const Expanded(child: Center(child: CircularProgressIndicator())),
        if (_snapshot != null)
          Expanded(
            child: sections.length == 1
                ? _sectionPage(sections.single)
                : TabBarView(
                    children: [for (final s in sections) _sectionPage(s)],
                  ),
          ),
      ],
    );
  }

  Widget _refreshButton() => IconButton(
    onPressed: _busy ? null : () => _refresh(),
    tooltip: t('refresh'),
    icon: const Icon(Icons.refresh),
  );

  @override
  Widget build(BuildContext context) {
    final sections = widget.sections;
    final tabs = sections.length > 1
        ? TabBar(
            isScrollable: true,
            tabs: [for (final s in sections) Tab(text: _sectionLabel(s))],
          )
        : null;
    final Widget page;
    if (widget.embedded) {
      page = tabs == null
          ? _body()
          : Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: ncPageInset(context) - NcSpace.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: tabs),
                      _refreshButton(),
                    ],
                  ),
                ),
                Expanded(child: _body()),
              ],
            );
    } else {
      page = Scaffold(
        appBar: AppBar(
          title: Text(t('androidNetwork')),
          actions: [_refreshButton()],
          bottom: tabs,
        ),
        body: _body(),
      );
    }
    return tabs == null
        ? page
        : DefaultTabController(length: sections.length, child: page);
  }
}

String? _mbps(Object? value) =>
    value is num ? (value / 1000).toStringAsFixed(2) : null;

int? _seconds(Object? milliseconds) =>
    milliseconds is int ? milliseconds ~/ 1000 : null;

class _ChannelTip extends StatelessWidget {
  const _ChannelTip({
    required this.good,
    required this.title,
    required this.body,
  });

  final bool good;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final color = good ? NcPalette.good : NcPalette.amber;
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.all(NcRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(NcSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              good ? Icons.verified_rounded : Icons.swap_horiz_rounded,
              color: color,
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
                  Text(body, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
