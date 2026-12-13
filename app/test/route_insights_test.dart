import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/route_insights.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/widgets/route_timeline.dart';

void main() {
  test('reads Android hop lines', () {
    final hop = parseTraceLine('3     103.4.145.1     12.4 ms')!;
    expect(hop.index, 3);
    expect(hop.address, '103.4.145.1');
    expect(hop.ms, 12.4);
    final silent = parseTraceLine('4     *')!;
    expect(silent.address, isNull);
    expect(silent.ms, isNull);
  });

  test('reads Windows tracert output as one block', () {
    const output = '''
Tracing route to 1.1.1.1 over a maximum of 16 hops

  1    <1 ms    <1 ms     1 ms  192.168.0.1
  2     8 ms     6 ms     7 ms  100.64.0.1
  3     *        *        *     Request timed out.
  4    45 ms    44 ms    46 ms  1.1.1.1

Trace complete.''';
    final hops = parseTrace([output]);
    expect(hops.map((hop) => hop.index), [1, 2, 3, 4]);
    expect(hops[0].ms, 0.5);
    expect(hops[1].ms, 6);
    expect(hops[2].address, isNull);
    expect(hops[3].address, '1.1.1.1');
  });

  test('places hops in zones', () {
    expect(hopZone('192.168.1.1'), HopZone.home);
    expect(hopZone('10.0.0.1'), HopZone.home);
    expect(hopZone('172.20.1.1'), HopZone.home);
    expect(hopZone('172.32.1.1'), HopZone.internet);
    expect(hopZone('100.64.3.2'), HopZone.carrierNat);
    expect(hopZone('8.8.8.8'), HopZone.internet);
    expect(hopZone('fe80::1'), HopZone.home);
    expect(hopZone('2606:4700::1111'), HopZone.internet);
    expect(hopZone(null), HopZone.silent);
  });

  test('finds the biggest delay jump', () {
    const hops = [
      TraceHop(1, '192.168.0.1', 1),
      TraceHop(2, '100.64.0.1', 8),
      TraceHop(3, null, null),
      TraceHop(4, '203.0.113.1', 95),
      TraceHop(5, '1.1.1.1', 100),
    ];
    final jump = biggestJump(hops)!;
    expect(jump.hop, 4);
    expect(jump.added, 87);
    expect(biggestJump(hops.take(2).toList()), isNull);
  });

  test('places a server against your own network', () {
    const owner = IpOwner(asn: 24389, countryCode: 'BD');
    expect(
      serverPlace(owner: owner, homeAsn: 24389, homeCountry: 'BD'),
      ServerPlace.insideIsp,
    );
    expect(
      serverPlace(owner: owner, homeAsn: 1, homeCountry: 'bd'),
      ServerPlace.inCountry,
    );
    expect(
      serverPlace(
        owner: const IpOwner(asn: 13335, countryCode: 'SG'),
        homeAsn: 24389,
        homeCountry: 'BD',
      ),
      ServerPlace.abroad,
    );
    expect(
      serverPlace(owner: null, homeAsn: 1, homeCountry: 'BD'),
      ServerPlace.unknown,
    );
  });

  testWidgets('route timeline shows zones, delays and owners', (tester) async {
    tester.view.physicalSize = const Size(340, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final t = const AppStrings(false).t;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: RouteTimeline(
              t: t,
              hops: const [
                TraceHop(1, '192.168.0.1', 0.5),
                TraceHop(2, '100.64.0.1', 7),
                TraceHop(3, null, null),
                TraceHop(4, '1.1.1.1', 44),
              ],
              owners: const {
                '1.1.1.1': IpOwner(
                  asn: 13335,
                  organization: 'Cloudflare',
                  countryCode: 'SG',
                ),
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your network'), findsOneWidget);
    expect(find.text('ISP shared address'), findsOneWidget);
    expect(find.text('No reply'), findsOneWidget);
    expect(find.text('<1 ms'), findsOneWidget);
    expect(find.text('44 ms'), findsOneWidget);
    expect(find.text('Cloudflare · AS13335 · SG'), findsOneWidget);
  });
}
