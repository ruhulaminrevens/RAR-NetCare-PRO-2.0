import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/network_labels.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../measurement.dart';
import '../models/network_profile.dart';
import '../models/speed_test_result.dart';
import '../services/device_info_service.dart';
import '../services/network_check_service.dart';
import '../services/account_service.dart';
import '../services/desktop_tray.dart';
import '../services/latency_probe.dart';
import '../services/network_diagnostic_service.dart';
import '../services/storage_service.dart';
import '../services/update_controller.dart';
import '../services/wifi_safety_service.dart';
import '../widgets/account_dialog.dart';
import '../widgets/home_hero.dart';
import 'endpoint_dialog.dart';
import 'history_page.dart';
import 'isp_page.dart';
import 'nearby_page.dart';
import 'settings_page.dart';
import 'signal_page.dart';
import 'speed_page.dart';
import 'tracker_page.dart';
import 'wifi_safety_page.dart';

/// Pages the shell can show. The first six have a place in the navigation;
/// Settings and the account open from the top bar.
enum ShellPage { home, signal, nearby, tracker, isp, history, safety, settings }

class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.storage,
    required this.isBangla,
    required this.themeMode,
    required this.onLanguageChanged,
    required this.onThemeModeChanged,
    this.diagnostics,
    this.checkService,
    this.updates,
    this.latencyProbe,
    this.deviceInfo,
    this.wifiSafety,
    super.key,
  });

  final StorageService storage;
  final bool isBangla;
  final ThemeMode themeMode;
  final ValueChanged<bool> onLanguageChanged;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final NetworkDiagnosticService? diagnostics;
  final NetworkCheckService? checkService;
  final UpdateController? updates;

  /// For tests; Home makes its own live ping otherwise.
  final LatencyProbe? latencyProbe;

  /// For tests; Home reads the real device otherwise.
  final DeviceInfoService? deviceInfo;

  /// For tests; the Wi-Fi Safety page checks the real connection otherwise.
  final WifiSafetyService? wifiSafety;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final _diagnostics = widget.diagnostics ?? NetworkDiagnosticService();
  final _liveMeter = platformMeter();
  late final _account = AccountService()..load();
  final _trackerSection = ValueNotifier<int>(0);
  final _visited = <ShellPage>{ShellPage.home};
  Target _target = Target.startup();
  ShellPage _page = ShellPage.home;
  ShellPage _lastMain = ShellPage.home;
  bool _loadingNetwork = true;
  String? _dismissedUpdate;
  NetworkSnapshot? _snapshot;
  NetworkProfile _profile = const NetworkProfile();
  List<SpeedTestResult> _history = const [];

  static const _mainPages = [
    ShellPage.home,
    ShellPage.signal,
    ShellPage.nearby,
    ShellPage.tracker,
    ShellPage.isp,
    ShellPage.history,
  ];

  @override
  void initState() {
    super.initState();
    _account.addListener(_onAccountChanged);
    _loadAll();
  }

  AccountState? _accountState;

  /// Logging in merges the cloud backup into the saved records, so read
  /// them again once the account settles.
  Future<void> _onAccountChanged() async {
    final state = _account.state;
    if (state == _accountState) return;
    _accountState = state;
    if (state == AccountState.working) return;
    final history = await widget.storage.loadHistory();
    if (mounted) setState(() => _history = history);
  }

  @override
  void dispose() {
    _trackerSection.dispose();
    _account
      ..removeListener(_onAccountChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final profile = await widget.storage.loadProfile();
    final history = await widget.storage.loadHistory();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _history = history;
    });
    await _refreshNetwork();
  }

  Future<void> _refreshNetwork() async {
    setState(() => _loadingNetwork = true);
    var snapshot = await _diagnostics.inspect(profile: _profile);
    final observation = await widget.storage.observePublicIp(
      snapshot.publicInfo?.ip,
      scope: networkObservationScope(snapshot, profileName: _profile.name),
    );
    snapshot = snapshot.withIpObservation(observation);
    if (!mounted) return;
    setState(() {
      _snapshot = snapshot;
      _loadingNetwork = false;
    });
  }

  Future<void> _onResult(SpeedTestResult result) async {
    await widget.storage.addResult(result);
    final history = await widget.storage.loadHistory();
    if (!mounted) return;
    setState(() => _history = history);
    // Logged in: back the new record up straight away.
    if (_account.user != null) {
      final merged = await _account.backUp(history);
      if (merged != null) await widget.storage.saveHistory(merged);
    }
  }

  Future<void> _onProfileSaved(NetworkProfile profile) async {
    await widget.storage.saveProfile(profile);
    if (!mounted) return;
    setState(() => _profile = profile);
    await _refreshNetwork();
  }

  Future<void> _clearHistory() async {
    await widget.storage.clearHistory();
    if (!mounted) return;
    setState(() => _history = const []);
  }

  Future<void> _chooseEndpoint(AppStrings strings) async {
    final updated = await showDialog<Target>(
      context: context,
      builder: (_) => EndpointDialog(target: _target, strings: strings),
    );
    if (mounted && updated != null) setState(() => _target = updated);
  }

  void _open(ShellPage page) {
    setState(() {
      _page = page;
      _visited.add(page);
      if (_mainPages.contains(page)) _lastMain = page;
    });
  }

  void _openTracker(int section) {
    _trackerSection.value = section;
    _open(ShellPage.tracker);
  }

  NcAccent get _accent => switch (_page) {
    ShellPage.signal => NcAccent.wifi,
    ShellPage.nearby => NcAccent.nearby,
    ShellPage.tracker => NcAccent.tracker,
    ShellPage.isp => NcAccent.isp,
    ShellPage.history => NcAccent.records,
    ShellPage.safety => NcAccent.safety,
    _ => NcAccent.home,
  };

  Widget _build(ShellPage page, AppStrings strings) {
    if (!_visited.contains(page)) return const SizedBox.shrink();
    void openHome() => _open(ShellPage.home);
    return switch (page) {
      ShellPage.home => SpeedPage(
        strings: strings,
        target: _target,
        snapshot: _snapshot,
        loadingNetwork: _loadingNetwork,
        onRefreshNetwork: _refreshNetwork,
        onResult: _onResult,
        onOpenFullCheck: () => _openTracker(0),
        recent: _history,
        onOpenRecords: () => _open(ShellPage.history),
        deviceInfo: widget.deviceInfo,
        hero: HomeHero(
          strings: strings,
          snapshot: _snapshot,
          loading: _loadingNetwork,
          onRefresh: _refreshNetwork,
          active: _page == ShellPage.home,
          probe: widget.latencyProbe,
          onOpenLatency: () => _openTracker(0),
          shortcuts: [
            HomeShortcut(
              label: strings.t('navSignal'),
              icon: Icons.network_wifi_rounded,
              accent: NcAccent.wifi,
              caption: _snapshot == null
                  ? null
                  : connectionLabel(strings, _snapshot),
              onTap: () => _open(ShellPage.signal),
            ),
            HomeShortcut(
              label: strings.t('navNearby'),
              icon: Icons.wifi_find_rounded,
              accent: NcAccent.nearby,
              caption: strings.t('nearbyCaption'),
              onTap: () => _open(ShellPage.nearby),
            ),
            HomeShortcut(
              label: strings.t('liveLatency'),
              icon: Icons.monitor_heart_rounded,
              accent: NcAccent.tracker,
              caption: strings.t('openTracker'),
              onTap: () => _openTracker(0),
            ),
            HomeShortcut(
              label: strings.t('navIsp'),
              icon: Icons.business_rounded,
              accent: NcAccent.isp,
              caption:
                  _snapshot?.publicInfo?.providerName ??
                  strings.t('ispCaption'),
              onTap: () => _open(ShellPage.isp),
            ),
            HomeShortcut(
              label: strings.t('navSafety'),
              icon: Icons.shield_rounded,
              accent: NcAccent.safety,
              caption: strings.t('safetyCaption'),
              onTap: () => _open(ShellPage.safety),
            ),
          ],
        ),
      ),
      ShellPage.signal => SignalPage(
        strings: strings,
        snapshot: _snapshot,
        onRefreshNetwork: _refreshNetwork,
        onOpenSpeedTest: openHome,
      ),
      ShellPage.nearby => NearbyPage(
        strings: strings,
        onOpenSpeedTest: openHome,
      ),
      ShellPage.tracker => TrackerPage(
        strings: strings,
        active: _page == ShellPage.tracker,
        section: _trackerSection,
        snapshot: _snapshot,
        loadingNetwork: _loadingNetwork,
        profile: _profile,
        storage: widget.storage,
        onSaveProfile: _onProfileSaved,
        checkService: widget.checkService,
      ),
      ShellPage.isp => IspPage(
        strings: strings,
        snapshot: _snapshot,
        history: _history,
        loading: _loadingNetwork,
        onRefresh: _refreshNetwork,
        storage: widget.storage,
        onSaveWan: (wan) => _onProfileSaved(
          NetworkProfile(
            name: _profile.name,
            gateway: _profile.gateway,
            routerWanIp: wan,
            switchIp: _profile.switchIp,
            serverIp: _profile.serverIp,
            remoteHost: _profile.remoteHost,
            remotePort: _profile.remotePort,
          ),
        ),
      ),
      ShellPage.history => HistoryPage(
        strings: strings,
        history: _history,
        onClear: _clearHistory,
        account: _account,
        onLogIn: () => showAccountDialog(
          context: context,
          strings: strings,
          account: _account,
          storage: widget.storage,
        ),
      ),
      ShellPage.safety => WifiSafetyPage(
        strings: strings,
        service: widget.wifiSafety,
      ),
      ShellPage.settings => SettingsPage(
        strings: strings,
        target: _target,
        onChooseEndpoint: () => _chooseEndpoint(strings),
        isBangla: widget.isBangla,
        themeMode: widget.themeMode,
        onLanguageChanged: widget.onLanguageChanged,
        onThemeModeChanged: widget.onThemeModeChanged,
        updates: widget.updates,
        liveMeter: _liveMeter,
        account: _account,
        storage: widget.storage,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.isBangla);
    final wide = MediaQuery.sizeOf(context).width >= 920;
    final items = [
      NcNavItem(
        icon: Icons.speed_outlined,
        selectedIcon: Icons.speed_rounded,
        label: strings.t('navHome'),
        accent: NcAccent.home,
      ),
      NcNavItem(
        icon: Icons.network_wifi_outlined,
        selectedIcon: Icons.network_wifi_rounded,
        label: strings.t('navSignal'),
        accent: NcAccent.wifi,
      ),
      NcNavItem(
        icon: Icons.wifi_find_outlined,
        selectedIcon: Icons.wifi_find_rounded,
        label: strings.t('navNearby'),
        accent: NcAccent.nearby,
      ),
      NcNavItem(
        icon: Icons.alt_route_outlined,
        selectedIcon: Icons.alt_route_rounded,
        label: strings.t('navTracker'),
        accent: NcAccent.tracker,
      ),
      NcNavItem(
        icon: Icons.business_outlined,
        selectedIcon: Icons.business_rounded,
        label: strings.t('navIsp'),
        accent: NcAccent.isp,
      ),
      NcNavItem(
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        label: strings.t('navRecords'),
        accent: NcAccent.records,
      ),
    ];
    final nav = NcNavBar(
      items: items,
      selectedIndex: _mainPages.indexOf(_page),
      onSelected: (index) => _open(_mainPages[index]),
      vertical: wide,
    );
    final stack = IndexedStack(
      index: _page.index,
      children: [for (final page in ShellPage.values) _build(page, strings)],
    );
    final updates = widget.updates;
    final mainPage = _mainPages.contains(_page);

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        titleSpacing: mainPage ? (wide ? 28 : 16) : 0,
        leading: mainPage
            ? null
            : IconButton(
                tooltip: strings.t('backHome'),
                onPressed: () => _open(_lastMain),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NcIconBadge(
              icon: Icons.monitor_heart_rounded,
              accent: NcAccent.home,
              size: NcIconSize.row,
            ),
            const SizedBox(width: NcSpace.sm + 2),
            // The brand stays in the bar on every page; each page names
            // itself in its own header below.
            Flexible(
              child: Text(
                'RAR NetCare PRO',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        actions: [
          ListenableBuilder(
            listenable: _account,
            builder: (context, _) {
              final user = _account.user;
              return IconButton(
                key: const ValueKey('accountAction'),
                tooltip: user == null
                    ? strings.t('accountLogIn')
                    : '${strings.t('accountSignedInAs')} · ${user.email}',
                onPressed: () => user == null
                    ? showAccountDialog(
                        context: context,
                        strings: strings,
                        account: _account,
                        storage: widget.storage,
                      )
                    : _open(ShellPage.settings),
                icon: user == null
                    ? const Icon(Icons.account_circle_outlined)
                    : CircleAvatar(
                        radius: 13,
                        backgroundColor: NcAccent.isp.color,
                        child: Text(
                          (user.name ?? user.email).characters.first
                              .toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
              );
            },
          ),
          IconButton(
            tooltip: strings.t('settings'),
            isSelected: _page == ShellPage.settings,
            onPressed: () => _open(ShellPage.settings),
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
          ),
          TextButton(
            onPressed: () => widget.onLanguageChanged(!widget.isBangla),
            child: Text(widget.isBangla ? 'EN' : 'বাংলা'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: NcBackdrop(
        accent: _accent,
        child: Column(
          children: [
            if (updates != null && _page != ShellPage.settings)
              ListenableBuilder(
                listenable: updates,
                builder: (context, child) {
                  final version =
                      updates.available?.version.toString() ??
                      (updates.playUpdateReady ? 'play' : null);
                  if (version == null || version == _dismissedUpdate) {
                    return const SizedBox.shrink();
                  }
                  return MaterialBanner(
                    leading: const Icon(Icons.system_update_outlined),
                    content: Text(
                      version == 'play'
                          ? strings.t('updatePlayAvailable')
                          : '${strings.t('updateAvailable')} · v$version',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => _open(ShellPage.settings),
                        child: Text(strings.t('viewUpdate')),
                      ),
                      IconButton(
                        tooltip: strings.t('dismissUpdate'),
                        onPressed: () =>
                            setState(() => _dismissedUpdate = version),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  );
                },
              ),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        nav,
                        Expanded(child: stack),
                      ],
                    )
                  : stack,
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide ? null : nav,
    );
  }
}
