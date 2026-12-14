import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/core/signal_insights.dart';
import 'package:netcare_pro/design/nc_theme.dart';
import 'package:netcare_pro/design/nc_tokens.dart';
import 'package:netcare_pro/widgets/signal_hero.dart';

void main() {
  testWidgets('mobile hero shows tower distance, fixes and SIM cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final strings = AppStrings(false);
    final insight = CellInsight.of(radio: 'LTE', rsrp: -116, timingAdvance: 5);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNetCareTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SignalHeroCard(
              t: strings.t,
              accent: NcAccent.home,
              icon: Icons.cell_tower_rounded,
              title: 'Carrier · 4G',
              level: insight.level,
              reading: -116,
              unit: 'dBm RSRP',
              distanceLabel: strings.t('towerDistance'),
              distance: insight.towerDistance,
              distanceHint: strings.t('towerDistanceHint'),
              problems: insight.problems,
              footer: SimCards(
                t: strings.t,
                sims: const [
                  {'slot': 1, 'carrier': 'Alpha', 'data': true},
                  {'slot': 2, 'carrier': 'Beta', 'data': false},
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Weak'), findsOneWidget);
    expect(find.text('390–470 m'), findsOneWidget);
    expect(find.text('Weak mobile signal'), findsOneWidget);
    expect(find.text('SIM 1 · Alpha · Default data SIM'), findsOneWidget);
    expect(find.text('SIM 2 · Beta'), findsOneWidget);
  });
}
