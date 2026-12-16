import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/bd_isps.dart';
import 'package:netcare_pro/core/isp_compare.dart';
import 'package:netcare_pro/core/isp_report.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/models/ip_intelligence.dart';
import 'package:netcare_pro/models/speed_test_result.dart';
import 'package:netcare_pro/services/storage_service.dart';
import 'package:netcare_pro/widgets/access_point_list.dart';
import 'package:netcare_pro/widgets/isp_compare.dart';
import 'package:shared_preferences/shared_preferences.dart';

SpeedTestResult _test(String isp, double down, {double ping = 20}) =>
    SpeedTestResult(
      timestamp: DateTime(2026, 1, 1),
      downloadMbps: down,
      uploadMbps: down / 2,
      pingMs: ping,
      jitterMs: 3,
      mode: 'test',
      publicInfo: PublicIpInfo(ip: '192.0.2.1', isp: isp),
    );

void main() {
  final strings = AppStrings(false);

  test('options merge tested providers with noted plans', () {
    final options = ispOptions(
      history: [_test('Link3', 40), _test('Link3', 60), _test('Amber', 20)],
      notes: {
        'link3': const IspNote(monthlyPrice: 1000, rating: 4),
        'Carnival': const IspNote(monthlyPrice: 800, planMbps: 50),
        'Notes only': const IspNote(note: 'just a note'),
      },
      current: 'Link3',
    );
    expect(options.map((o) => o.name), ['Link3', 'Amber', 'Carnival']);
    final link3 = options.first;
    expect(link3.isCurrent, isTrue);
    expect(link3.measured, isTrue);
    expect(link3.speedMbps, 50);
    expect(link3.costPerMbps, 20);
    expect(link3.rating, 4);
    final carnival = options.last;
    expect(carnival.measured, isFalse);
    expect(carnival.speedMbps, 50);
    expect(carnival.costPerMbps, 16);
  });

  test('comparison badges, budget and pick', () {
    const current = IspOption(
      name: 'Now',
      isCurrent: true,
      tests: 3,
      averageDownload: 30,
      averagePing: 25,
      monthlyPrice: 1200,
      rating: 3,
    );
    const cheaper = IspOption(
      name: 'Cheap',
      planMbps: 60,
      monthlyPrice: 900,
      rating: 4,
    );
    const premium = IspOption(
      name: 'Premium',
      planMbps: 200,
      monthlyPrice: 3000,
      rating: 5,
    );
    var comparison = IspComparison.of([current, cheaper, premium]);
    expect(comparison.badges['Cheap'], contains(IspBadge.bestValue));
    expect(comparison.badges['Premium'], contains(IspBadge.fastest));
    expect(comparison.badges['Premium'], contains(IspBadge.topRated));
    expect(comparison.badges['Now'], contains(IspBadge.lowestPing));

    comparison = IspComparison.of([current, cheaper, premium], budget: 1500);
    expect(comparison.badges['Premium'], contains(IspBadge.overBudget));
    expect(comparison.pick?.name, 'Cheap');
    expect(ispDifferences(strings, cheaper, comparison.current), [
      '৳300 a month less than now',
      '30 Mbps faster',
    ]);

    comparison = IspComparison.of([current, premium], budget: 500);
    expect(comparison.pick, isNull);
    expect(IspComparison.of([current]).pick, isNull);
  });

  test('access points sort with the connected one first', () {
    const points = [
      AccessPoint(ssid: 'b', rssi: -70, frequency: 5200),
      AccessPoint(ssid: 'A', rssi: -50, frequency: 2412),
      AccessPoint(ssid: null, rssi: -40, frequency: 2437),
      AccessPoint(ssid: 'mine', rssi: -80, frequency: 5180, role: 'connected'),
    ];
    String names(AccessPointSort sort) =>
        sortAccessPoints(points, sort).map((p) => p.ssid ?? '?').join(',');
    expect(names(AccessPointSort.signal), 'mine,?,A,b');
    expect(names(AccessPointSort.channel), 'mine,A,?,b');
    expect(names(AccessPointSort.name), 'mine,A,b,?');
  });

  testWidgets('compare card adds a plan and suggests it at 320 px', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.saveIspNote('Now Net', const IspNote(monthlyPrice: 1200));
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.dark),
        home: Scaffold(
          body: ListView(
            children: [
              IspCompareCard(
                strings: strings,
                storage: storage,
                history: [_test('Now Net', 30), _test('Now Net', 30)],
                current: 'Now Net',
                openSearch: (uri) async {
                  opened.add(uri);
                  return true;
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Add the plans'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ispAddCandidate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ispCandSave')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name and a price or speed'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('ispCandName')),
      'Fiber Plus',
    );
    await tester.enterText(find.byKey(const ValueKey('ispCandPrice')), '1000');
    await tester.enterText(find.byKey(const ValueKey('ispCandPlan')), '80');
    await tester.tap(find.byKey(const ValueKey('ispCandStar4')));
    await tester.tap(find.byKey(const ValueKey('ispCandSave')));
    await tester.pumpAndSettle();

    expect(find.text('Best pick for you: Fiber Plus'), findsOneWidget);
    expect(find.textContaining('৳200 a month less than now'), findsWidgets);
    expect(find.text('Best value'), findsOneWidget);
    expect((await storage.loadIspNotes())['Fiber Plus']!.rating, 4);

    await tester.enterText(find.byKey(const ValueKey('ispBudget')), '1100');
    await tester.pumpAndSettle();
    expect(find.text('Over budget'), findsOneWidget);
    expect(find.text('Best pick for you: Fiber Plus'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('ispBudget')), '900');
    await tester.pumpAndSettle();
    expect(find.text('Over budget'), findsNWidgets(2));
    expect(find.textContaining('Nothing within your budget'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ispFindNearby')));
    await tester.pumpAndSettle();
    expect(opened.single.host, 'www.google.com');
    expect(tester.takeException(), isNull);
  });

  test(
    'Bangladesh ISP suggestions match, skip known ones and other countries',
    () {
      final all = ispSuggestions();
      expect(all.length, 8);
      expect(ispSuggestions(countryCode: 'US'), isEmpty);
      expect(ispSuggestions(countryCode: 'bd'), isNotEmpty);
      expect(ispSuggestions(query: 'link').first.name, 'Link3 Technologies');
      expect(ispSuggestions(query: 'grameen').single.name, 'Grameenphone');
      expect(
        ispSuggestions(query: 'amber', exclude: ['Amber IT Limited']),
        isEmpty,
      );
      expect(sameIsp('Carnival Internet', 'Carnival Assure Ltd.'), isTrue);
      expect(sameIsp('Link3 Technologies Ltd', 'Robi'), isFalse);
      expect(
        ispMapSearch('Dhaka').queryParameters['query'],
        'internet service provider in Dhaka',
      );
      expect(
        ispMapSearch(null).queryParameters['query'],
        'internet service provider near me',
      );
    },
  );

  testWidgets('compare card suggests Bangladesh ISPs for the city', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    tester.view.physicalSize = const Size(412, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.dark),
        home: Scaffold(
          body: ListView(
            children: [
              IspCompareCard(
                strings: strings,
                storage: storage,
                history: [_test('Amber IT Limited', 50)],
                current: 'Amber IT Limited',
                city: 'Dhaka',
                countryCode: 'BD',
                openSearch: (uri) async {
                  opened.add(uri);
                  return true;
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Popular ISPs to compare in Dhaka'), findsOneWidget);
    expect(find.byKey(const ValueKey('ispSuggest:Amber IT')), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('ispSuggest:Link3 Technologies')),
    );
    await tester.pumpAndSettle();
    final name = tester.widget<TextField>(
      find.byKey(const ValueKey('ispCandName')),
    );
    expect(name.controller!.text, 'Link3 Technologies');

    await tester.enterText(find.byKey(const ValueKey('ispCandName')), 'car');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('ispNameSuggest:Carnival Internet')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('ispCandName')))
          .controller!
          .text,
      'Carnival Internet',
    );
    await tester.enterText(find.byKey(const ValueKey('ispCandPrice')), '1000');
    await tester.tap(find.byKey(const ValueKey('ispCandSave')));
    await tester.pumpAndSettle();
    expect(
      (await storage.loadIspNotes())['Carnival Internet']!.monthlyPrice,
      1000,
    );

    await tester.tap(find.text('Find ISPs in Dhaka on the map'));
    await tester.pumpAndSettle();
    expect(
      opened.single.queryParameters['query'],
      'internet service provider in Dhaka',
    );
    expect(tester.takeException(), isNull);
  });
}
