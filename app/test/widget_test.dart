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
            darkMode: true,
            onLanguageChanged: (_) {},
            onDarkModeChanged: (_) {},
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
