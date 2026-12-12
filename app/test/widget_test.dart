import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/measurement.dart';
import 'package:netcare_pro/models/network_profile.dart';
import 'package:netcare_pro/screens/home_shell.dart';
import 'package:netcare_pro/services/network_diagnostic_service.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestDiagnostics extends NetworkDiagnosticService {
  @override
  Future<NetworkSnapshot> inspect({NetworkProfile? profile}) async =>
      NetworkSnapshot(
        timestamp: DateTime.utc(2026),
        internetAvailable: true,
        localAddresses: const [],
        connectionKinds: const [ConnectionKind.wifi],
        dnsLatencyMs: 10,
        tailscaleDetected: false,
        checks: const [],
      );
}

void main() {
  test('theme restores the previous setting and persists Auto', () async {
    SharedPreferences.setMockInitialValues({'dark_mode': false});
    final storage = StorageService();
    expect((await storage.loadPreferences()).themeMode, ThemeMode.light);
    await storage.saveThemeMode(ThemeMode.system);
    await storage.saveLanguage(true);
    final preferences = await storage.loadPreferences();
    expect(preferences.themeMode, ThemeMode.system);
    expect(preferences.isBangla, isTrue);
  });

  testWidgets(
    'Android diagnostics requests permission on demand and shows scan age',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const channel = MethodChannel('netcare/android_diagnostics');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      var locationAllowed = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'requestLocation') {
          locationAllowed = true;
          return null;
        }
        return switch (call.method) {
          'snapshot' => {
            'location': locationAllowed,
            'locationOn': true,
            'wifiOn': true,
            'wifi': {'frequency': 5180, 'rssi': -51, 'phy': 866},
          },
          'nearby' => {
            'state': 'cached',
            'frequency': 5180,
            'widthKnown': true,
            'networks': [
              {
                'ssid': 'Test access point',
                'frequency': 5180,
                'rssi': -61,
                'ageSeconds': 93,
                'role': 'sameChannel',
              },
            ],
          },
          _ => throw MissingPluginException(call.method),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            storage: StorageService(),
            diagnostics: TestDiagnostics(),
            isBangla: false,
            themeMode: ThemeMode.dark,
            onLanguageChanged: (_) {},
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diagnostics').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Android network'));
      await tester.pumpAndSettle();
      expect(find.text('-51 dBm'), findsOneWidget);
      expect(calls, ['snapshot']);

      await tester.tap(find.text('Nearby Wi-Fi'));
      await tester.pumpAndSettle();
      expect(find.text('Scan now'), findsNothing);
      await tester.tap(find.text('Allow precise location'));
      await tester.pumpAndSettle();
      expect(calls, ['snapshot', 'requestLocation', 'snapshot']);

      await tester.tap(find.text('Scan now'));
      await tester.pumpAndSettle();
      expect(find.textContaining('cached scan'), findsOneWidget);
      expect(
        find.textContaining('Same channel · Sample age 93 s'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [360.0, 1280.0]) {
    testWidgets('complete navigation and live default fit at $width', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            storage: StorageService(),
            diagnostics: TestDiagnostics(),
            isBangla: false,
            themeMode: ThemeMode.dark,
            onLanguageChanged: (_) {},
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(Target.startup().isDemo, isFalse);
      expect(Target.startup().token, isEmpty);
      expect(find.text('Start test'), findsOneWidget);
      expect(find.text('Quick'), findsOneWidget);
      expect(find.text('Balanced'), findsOneWidget);
      expect(find.text('Deep'), findsOneWidget);
      await tester.tap(find.text('Diagnostics').first);
      await tester.pumpAndSettle();
      expect(find.text('Custom network profile'), findsOneWidget);
      await tester.tap(find.text('History').first);
      await tester.pumpAndSettle();
      expect(find.text('No tests yet'), findsOneWidget);
      await tester.tap(find.text('Monitor').first);
      await tester.pumpAndSettle();
      expect(find.text('Start monitor'), findsOneWidget);
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test server'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
