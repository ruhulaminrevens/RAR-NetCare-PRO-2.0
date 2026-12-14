import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/isp_report.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/models/speed_test_result.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:netcare_pro/widgets/isp_insights.dart';
import 'package:shared_preferences/shared_preferences.dart';

SpeedTestResult _result(DateTime at, double down, {double ping = 20}) =>
    SpeedTestResult(
      timestamp: at,
      downloadMbps: down,
      uploadMbps: down / 2,
      pingMs: ping,
      jitterMs: 3,
      mode: 'test',
    );

void main() {
  final strings = AppStrings(false);

  test('day parts follow local clock hours', () {
    expect(dayPartOf(DateTime(2026, 1, 1, 6)), DayPart.morning);
    expect(dayPartOf(DateTime(2026, 1, 1, 11, 59)), DayPart.morning);
    expect(dayPartOf(DateTime(2026, 1, 1, 12)), DayPart.afternoon);
    expect(dayPartOf(DateTime(2026, 1, 1, 17)), DayPart.evening);
    expect(dayPartOf(DateTime(2026, 1, 1, 22)), DayPart.night);
    expect(dayPartOf(DateTime(2026, 1, 1, 3)), DayPart.night);
  });

  test('summary averages, steadiness and plan share', () {
    final results = [
      _result(DateTime(2026, 1, 1, 8), 100),
      _result(DateTime(2026, 1, 1, 9), 80),
      _result(DateTime(2026, 1, 2, 20), 20, ping: 60),
      _result(DateTime(2026, 1, 3, 20), 40, ping: 40),
    ];
    final summary = IspSummary.of(results);
    expect(summary.tests, 4);
    expect(summary.averageDownload, 60);
    expect(summary.bestDownload, 100);
    expect(summary.averagePing, 35);
    // 100 and 80 reach 70% of 60 (42); 20 and 40 do not.
    expect(summary.steadyShare, .5);
    expect(summary.byDayPart[DayPart.morning], 90);
    expect(summary.byDayPart[DayPart.evening], 30);
    expect(summary.fastestAndSlowest, (DayPart.morning, DayPart.evening));
    expect(summary.planShare(100), .6);
    expect(summary.planShare(null), isNull);
    expect(summary.first, DateTime(2026, 1, 1, 8));
    expect(summary.last, DateTime(2026, 1, 3, 20));
  });

  test('empty history gives no figures', () {
    final summary = IspSummary.of(const []);
    expect(summary.averageDownload, isNull);
    expect(summary.steadyShare, isNull);
    expect(summary.fastestAndSlowest, isNull);
  });

  test('note round-trips through json and drops empty fields', () {
    const note = IspNote(rating: 4, planMbps: 50, note: 'ok');
    expect(IspNote.fromJson(note.toJson()).rating, 4);
    expect(IspNote.fromJson(note.toJson()).planMbps, 50);
    expect(const IspNote().toJson(), isEmpty);
    expect(note.copyWith(rating: () => null).rating, isNull);
  });

  test('report lists results and leaves out the IP address', () {
    final report = buildIspReport(
      t: strings.t,
      provider: 'Link3',
      asn: 23688,
      location: 'Dhaka, BD',
      summary: IspSummary.of([
        _result(DateTime(2026, 1, 1, 8), 100),
        _result(DateTime(2026, 1, 2, 20), 20),
      ]),
      note: const IspNote(rating: 3, planMbps: 80, note: 'Evening drops'),
      now: DateTime(2026, 1, 5),
    );
    expect(report, contains('Link3 (AS23688)'));
    expect(report, contains('Average download: 60.0 Mbps'));
    expect(report, contains('Plan speed: 80 Mbps · Plan delivered 75%'));
    expect(report, contains('Fastest: Morning (6–12)'));
    expect(report, contains('My rating: 3/5'));
    expect(report, contains('My note: Evening drops'));
    expect(report, contains('2026-01-05'));
  });

  test('storage keeps notes per provider and removes empty ones', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.saveIspNote('A', const IspNote(rating: 5));
    await storage.saveIspNote('B', const IspNote(note: 'slow'));
    var notes = await storage.loadIspNotes();
    expect(notes['A']!.rating, 5);
    expect(notes['B']!.note, 'slow');
    await storage.saveIspNote('A', const IspNote());
    notes = await storage.loadIspNotes();
    expect(notes.containsKey('A'), isFalse);
  });

  testWidgets('rating, plan and day parts render at 320 px', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final results = [
      _result(DateTime(2026, 1, 1, 8), 100),
      _result(DateTime(2026, 1, 2, 20), 20),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.dark),
        home: Scaffold(
          body: ListView(
            children: [
              DayPartCard(strings: strings, summary: IspSummary.of(results)),
              IspNotesCard(
                strings: strings,
                provider: 'Link3',
                asn: 23688,
                location: null,
                results: results,
                storage: storage,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fastest: Morning · Slowest: Evening'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ispStar4')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
    await tester.enterText(find.byKey(const ValueKey('ispPlan')), '120');
    await tester.pumpAndSettle();
    expect(find.text('Plan delivered'), findsOneWidget);
    final saved = await storage.loadIspNotes();
    expect(saved['Link3']!.rating, 4);
    expect(saved['Link3']!.planMbps, 120);
    expect(tester.takeException(), isNull);
  });
}
