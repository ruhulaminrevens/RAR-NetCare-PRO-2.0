import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../services/windows_wifi.dart';
import 'android_network_page.dart';
import 'section_scaffold.dart';

/// The Nearby tab: Wi-Fi networks around this device and how crowded their
/// channels are.
class NearbyPage extends StatelessWidget {
  const NearbyPage({
    required this.strings,
    required this.onOpenSpeedTest,
    super.key,
  });

  final AppStrings strings;
  final VoidCallback onOpenSpeedTest;

  @override
  Widget build(BuildContext context) {
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final windows = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    final pad = NcSpace.page(MediaQuery.sizeOf(context).width);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeaderBar(
          title: strings.t('navNearby'),
          subtitle: strings.t('nearbySubtitle'),
          icon: Icons.wifi_find_rounded,
          accent: NcAccent.nearby,
        ),
        Expanded(
          child: android || windows
              ? AndroidNetworkPage(
                  strings: strings,
                  onOpenSpeedTest: onOpenSpeedTest,
                  embedded: true,
                  sections: const [AndroidNetworkSection.nearby],
                  // Windows lists Wi-Fi through its own netsh command.
                  radio: windows ? WindowsWifi().call : null,
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(pad, NcSpace.sm, pad, 120),
                  children: [
                    NcCard(
                      accent: NcAccent.nearby.color,
                      child: Row(
                        children: [
                          const NcIconBadge(
                            icon: Icons.wifi_find_rounded,
                            accent: NcAccent.nearby,
                            size: 36,
                          ),
                          const SizedBox(width: NcSpace.md),
                          Expanded(child: Text(strings.t('nearbyNotHere'))),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
