import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/services/latency_probe.dart';

void main() {
  test('ping is the middle of recent answers; loss counts misses', () async {
    final answers = <Duration?>[
      const Duration(milliseconds: 20),
      null,
      const Duration(milliseconds: 40),
      const Duration(milliseconds: 300),
    ];
    final probe = LatencyProbe(connect: (_) async => answers.removeAt(0));
    await probe.probe();
    expect(probe.ping, 20);
    expect(probe.loss, isNull, reason: 'needs three tries first');
    await probe.probe();
    await probe.probe();
    expect(probe.loss, closeTo(33.3, .1));
    await probe.probe();
    expect(probe.ping, 40);
    expect(probe.loss, 25);
    expect(probe.pingTone, LatencyTone.good);
    expect(probe.lossTone, LatencyTone.poor);
  });

  test('keeps only the last window of results', () async {
    final probe = LatencyProbe(
      connect: (_) async => const Duration(milliseconds: 10),
      window: 4,
    );
    for (var i = 0; i < 9; i++) {
      await probe.probe();
    }
    expect(probe.results, hasLength(4));
    expect(probe.loss, 0);
  });

  test('a blocked resolver switches to the other one', () async {
    final asked = <String>[];
    final probe = LatencyProbe(
      connect: (host) async {
        asked.add(host);
        return host == '8.8.8.8' ? const Duration(milliseconds: 30) : null;
      },
    );
    for (var i = 0; i < 5; i++) {
      await probe.probe();
    }
    expect(probe.host, '8.8.8.8');
    expect(probe.results, isEmpty);
    await probe.probe();
    expect(asked.last, '8.8.8.8');
    expect(probe.ping, 30);
  });

  test('a probe still running is not started twice', () async {
    var calls = 0;
    final probe = LatencyProbe(
      connect: (_) async {
        calls += 1;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return const Duration(milliseconds: 15);
      },
    );
    await Future.wait([probe.probe(), probe.probe()]);
    expect(calls, 1);
  });

  test('tones and text', () {
    expect(pingToneOf(null), LatencyTone.none);
    expect(pingToneOf(59), LatencyTone.good);
    expect(pingToneOf(100), LatencyTone.fair);
    expect(pingToneOf(150), LatencyTone.poor);
    expect(lossToneOf(0), LatencyTone.good);
    expect(lossToneOf(5), LatencyTone.fair);
    expect(lossToneOf(10), LatencyTone.poor);
    expect(pingText(22.6), '23 ms');
    expect(pingText(null), '–');
    expect(lossText(4.6), '5%');
    expect(lossText(null), '–');
  });
}
