import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'services/storage_service.dart';
import 'services/update_controller.dart';

class NetCareApp extends StatefulWidget {
  const NetCareApp({super.key});

  @override
  State<NetCareApp> createState() => _NetCareAppState();
}

class _NetCareAppState extends State<NetCareApp> with WidgetsBindingObserver {
  final StorageService _storage = StorageService();
  late final UpdateController _updates = UpdateController(_storage);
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
  }

  Future<void> _setLanguage(bool value) async {
    setState(() => _isBangla = value);
    await _storage.saveLanguage(value);
  }

  Future<void> _setThemeMode(ThemeMode value) async {
    setState(() => _themeMode = value);
    await _storage.saveThemeMode(value);
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF31D6C4);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RAR NetCare PRO',
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF2F6F8),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
          surface: const Color(0xFF0D1B2A),
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF07111F),
      ),
      home: HomeShell(
        storage: _storage,
        isBangla: _isBangla,
        themeMode: _themeMode,
        onLanguageChanged: _setLanguage,
        onThemeModeChanged: _setThemeMode,
        updates: _updates,
      ),
    );
  }
}
