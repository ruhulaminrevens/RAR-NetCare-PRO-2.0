import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/core/signal_insights.dart';

void main() {
  test('Wi-Fi levels follow common RSSI bands', () {
    expect(wifiLevel(-50), SignalLevel.excellent);
    expect(wifiLevel(-62), SignalLevel.good);
    expect(wifiLevel(-70), SignalLevel.fair);
    expect(wifiLevel(-80), SignalLevel.weak);
    expect(wifiLevel(null), SignalLevel.unknown);
    expect(wifiLevel(0), SignalLevel.unknown);
  });

  test('Wi-Fi distance grows as the signal weakens', () {
    final near = wifiDistance(-45, 5180)!;
    final far = wifiDistance(-75, 5180)!;
    expect(near.max, lessThan(far.min));
    expect(near.min, lessThanOrEqualTo(near.max));
    expect(wifiDistance(null, 5180), isNull);
    expect(wifiDistance(-51, 5180)!.label, '1.5–1.7 m');
  });

  test('Wi-Fi insight names problems and ready uses', () {
    final weak = WifiInsight.of(rssi: -80, linkMbps: 6, frequencyMhz: 2437);
    expect(weak.problems.map((p) => p.titleKey), ['problemWeakWifi']);
    expect(weak.useCases.where((u) => u.ready).map((u) => u.key), [
      'useBrowsing',
    ]);

    final crowded = WifiInsight.of(rssi: -55, linkMbps: 72, frequencyMhz: 2412);
    expect(crowded.problems.map((p) => p.titleKey), ['problemOn24']);

    final slowLink = WifiInsight.of(
      rssi: -50,
      linkMbps: 24,
      frequencyMhz: 5200,
    );
    expect(slowLink.problems.map((p) => p.titleKey), ['problemLowLinkRate']);

    final strong = WifiInsight.of(rssi: -50, linkMbps: 866, frequencyMhz: 5180);
    expect(strong.problems, isEmpty);
    expect(strong.useCases.every((u) => u.ready), isTrue);
  });

  test('Cell levels and timing advance distance', () {
    expect(cellLevel(-80), SignalLevel.excellent);
    expect(cellLevel(-90), SignalLevel.good);
    expect(cellLevel(-105), SignalLevel.fair);
    expect(cellLevel(-118), SignalLevel.weak);

    final band = lteTowerDistance(5)!;
    expect(band.min, closeTo(390.6, 0.1));
    expect(band.max, closeTo(468.7, 0.1));
    expect(band.label, '390–470 m');
    expect(lteTowerDistance(null), isNull);
    expect(lteTowerDistance(-1), isNull);
    expect(lteTowerDistance(2000), isNull);
  });

  test('Cell insight only uses timing advance on LTE', () {
    expect(CellInsight.of(radio: 'NR', timingAdvance: 4).towerDistance, isNull);
    expect(
      CellInsight.of(radio: 'LTE', timingAdvance: 4).towerDistance,
      isNotNull,
    );
    expect(CellInsight.of(rsrp: -118).problems.map((p) => p.titleKey), [
      'problemWeakCell',
    ]);
    expect(CellInsight.of(rsrp: -95, sinr: 1).problems.map((p) => p.titleKey), [
      'problemInterference',
    ]);
    expect(
      CellInsight.of(
        rsrp: -95,
        sinr: 8,
        rsrq: -18,
      ).problems.map((p) => p.titleKey),
      ['problemBusyCell'],
    );
  });
}
