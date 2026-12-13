import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/channel_planner.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/widgets/channel_map.dart';

void main() {
  test('band and channel from frequency', () {
    expect(wifiBand(2437), '2.4 GHz');
    expect(wifiChannel(2437), 6);
    expect(wifiBand(5180), '5 GHz');
    expect(wifiChannel(5180), 36);
    expect(wifiBand(6115), '6 GHz');
    expect(wifiChannel(2484), 14);
    expect(wifiChannel(null), isNull);
  });

  test('2.4 GHz neighbours overlap within four channels', () {
    expect(channelOverlap('2.4 GHz', 6, 6), 1);
    expect(channelOverlap('2.4 GHz', 6, 8), closeTo(0.6, 0.001));
    expect(channelOverlap('2.4 GHz', 1, 6), 0);
    expect(channelOverlap('5 GHz', 36, 44), 0.5);
    expect(channelOverlap('5 GHz', 36, 149), 0);
  });

  test('suggests a quieter 2.4 GHz channel when yours is crowded', () {
    final advice = planChannels('2.4 GHz', const [
      ChannelSignal(channel: 6, rssi: -50, connected: true),
      ChannelSignal(channel: 6, rssi: -55),
      ChannelSignal(channel: 6, rssi: -58),
      ChannelSignal(channel: 7, rssi: -65),
      ChannelSignal(channel: 1, rssi: -82),
    ], currentChannel: 6)!;
    expect(advice.best.channel, 11);
    expect(advice.current!.channel, 6);
    expect(advice.current!.networks, 3);
    expect(advice.shouldMove, isTrue);
  });

  test('keeps a channel that is already quiet', () {
    final advice = planChannels('2.4 GHz', const [
      ChannelSignal(channel: 11, rssi: -50, connected: true),
      ChannelSignal(channel: 1, rssi: -70),
    ], currentChannel: 11)!;
    expect(advice.best.channel, 6);
    expect(advice.shouldMove, isFalse);
  });

  test('no advice for 6 GHz or an empty scan', () {
    expect(
      planChannels('6 GHz', const [ChannelSignal(channel: 5, rssi: -60)]),
      isNull,
    );
    expect(planChannels('2.4 GHz', const []), isNull);
  });

  testWidgets('channel map names a network when tapped', (tester) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.light),
        home: Scaffold(
          body: ChannelMap(
            band: '2.4 GHz',
            signals: const [
              ChannelSignal(
                channel: 1,
                rssi: -50,
                label: 'Home',
                connected: true,
              ),
              ChannelSignal(channel: 11, rssi: -70),
            ],
            bestChannel: 6,
            hiddenLabel: 'Hidden network',
            bestLabel: 'Best',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byType(CustomPaint).last);
    await tester.tapAt(Offset(box.right - 30, box.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('Hidden network · ch 11 · -70 dBm'), findsOneWidget);
    await tester.tapAt(Offset(box.left + 20, box.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('Home · ch 1 · -50 dBm'), findsOneWidget);
  });
}
