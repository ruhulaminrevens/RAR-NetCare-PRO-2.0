import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'design/nc_theme.dart';
import 'core/app_strings.dart';
import 'screens/home_shell.dart';
import 'services/desktop_tray.dart';
import 'services/live_meter.dart';
import 'services/storage_service.dart';
import 'services/update_controller.dart';
import 'widgets/tray_panel.dart';

class NetCareApp extends StatefulWidget {
  const NetCareApp({super.key});

  @override
  State<NetCareApp> createState() => _NetCareAppState();
}

class _NetCareAppState extends State<NetCareApp> with WidgetsBindingObserver {
  final StorageService _storage = StorageService();
  late final UpdateController _updates = UpdateController(_storage);
  final DesktopTray _tray = DesktopTray.shared;
  bool _isBangla = false;
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restorePreferences();
    unawaited(_updates.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _updates.resumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updates.dispose();
    super.dispose();
  }

  Future<void> _restorePreferences() async {
    final preferences = await _storage.loadPreferences();
    if (!mounted) return;
    setState(() {
      _isBangla = preferences.isBangla;
      _themeMode = preferences.themeMode;
    });
    unawaited(LiveMeter().setLanguage(preferences.isBangla));
    unawaited(_tray.init(bangla: preferences.isBangla));
  }

  Future<void> _setLanguage(bool value) async {
    setState(() => _isBangla = value);
    await _storage.saveLanguage(value);
    await LiveMeter().setLanguage(value);
    _tray.setLanguage(value);
  }

  Future<void> _setThemeMode(ThemeMode value) async {
    setState(() => _themeMode = value);
    await _storage.saveThemeMode(value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RAR NetCare PRO',
      themeMode: _themeMode,
      theme: buildNetCareTheme(Brightness.light),
      darkTheme: buildNetCareTheme(Brightness.dark),
      home: ListenableBuilder(
        listenable: _tray,
        child: HomeShell(
          storage: _storage,
          isBangla: _isBangla,
          themeMode: _themeMode,
          onLanguageChanged: _setLanguage,
          onThemeModeChanged: _setThemeMode,
          updates: _updates,
        ),
        // The same tree either way, so the app keeps its place while the
        // window is shown as the small tray panel.
        builder: (context, shell) => Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: _tray.panel,
              child: TickerMode(enabled: !_tray.panel, child: shell!),
            ),
            if (_tray.panel)
              TrayPanel(tray: _tray, strings: AppStrings(_isBangla)),
          ],
        ),
      ),
    );
  }
}
