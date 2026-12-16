import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/models/speed_test_result.dart';
import 'package:netcare_pro/screens/history_page.dart';

SpeedTestResult result(int minute, String connection, double down) =>
    SpeedTestResult(
      timestamp: DateTime.utc(2026, 12, 16, 9, minute),
      downloadMbps: down,
      uploadMbps: down / 2,
      pingMs: 10,
      jitterMs: 1,
      mode: 'balanced',
      connectionType: connection,
    );

void main() {
  testWidgets('History sums up tests, filters and asks before clearing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var cleared = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryPage(
            strings: const AppStrings(false),
            history: [
              result(2, 'wifi', 80),
              result(1, 'ethernet', 200),
              result(0, 'wifi', 40),
            ],
            onClear: () async => cleared++,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Average download'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);

    // A connection filter hides the other kind's tests.
    final cards = find.byTooltip('Copy report').evaluate().length;
    expect(cards, 3);
    await tester.tap(find.widgetWithText(ChoiceChip, 'ethernet'));
    await tester.pump();
    expect(find.byTooltip('Copy report').evaluate().length, 1);

    // Clearing asks first, and Cancel keeps the history.
    await tester.tap(find.byTooltip('Clear history'));
    await tester.pumpAndSettle();
    expect(find.text('Clear all history?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(cleared, 0);
    await tester.tap(find.byTooltip('Clear history'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear history'));
    await tester.pumpAndSettle();
    expect(cleared, 1);
  });
}
