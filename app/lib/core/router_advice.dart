/// Router setting advice built from what the app can measure on this device.
///
/// The app never logs in to the router or changes anything there. It works
/// out which settings are worth changing and the exact values to use, and the
/// user applies them in the router's own admin page.
library;

import '../models/ip_intelligence.dart';
import 'channel_planner.dart';

enum RouterTipLevel { fix, improve, check, good }

/// One piece of advice. Its text lives in AppStrings under `rt_<id>_title`,
/// `rt_<id>_body` and, when [hasWhere], `rt_<id>_where`, with `{name}`
/// placeholders filled from [values].
class RouterTip {
  const RouterTip(
    this.id,
    this.level, {
    this.values = const {},
    this.setting,
    this.hasWhere = true,
  });

  final String id;
  final RouterTipLevel level;
  final Map<String, String> values;

  /// The value to type into the router, when there is one to copy.
  final String? setting;
  final bool hasWhere;
}

class RouterFacts {
  const RouterFacts({
    this.onWifi = false,
    this.onMobile = false,
    this.band,
    this.channel,
    this.rssi,
    this.channelAdvice,
    this.hasIpv6 = false,
    this.ipAccess,
    this.ipStability,
    this.dnsMs,
  });

  final bool onWifi;
  final bool onMobile;
  final String? band;
  final int? channel;
  final int? rssi;
  final ChannelAdvice? channelAdvice;
  final bool hasIpv6;
  final IpAccessType? ipAccess;
  final IpStability? ipStability;
  final double? dnsMs;
}

/// Works out what to change on the router, most useful first.
List<RouterTip> routerTips(RouterFacts facts) {
  final tips = <RouterTip>[];
  final rssi = facts.rssi;
  final band = facts.band;

  if (facts.onWifi && rssi != null) {
    if (rssi < -72) {
      tips.add(
        RouterTip('placement', RouterTipLevel.fix, values: {'rssi': '$rssi'}),
      );
    }
    if (band == '2.4 GHz' && rssi >= -65) {
      tips.add(const RouterTip('use5g', RouterTipLevel.improve));
    }
    if (band == '5 GHz' && rssi < -75) {
      tips.add(const RouterTip('far5g', RouterTipLevel.check));
    }
  }

  final advice = facts.channelAdvice;
  if (advice != null && advice.shouldMove) {
    tips.add(
      RouterTip(
        'channel',
        RouterTipLevel.fix,
        values: {
          'band': advice.band,
          'current': '${advice.current!.channel}',
          'best': '${advice.best.channel}',
        },
        setting: '${advice.best.channel}',
      ),
    );
  } else if (advice != null && advice.current != null) {
    tips.add(
      RouterTip(
        'channelOk',
        RouterTipLevel.good,
        values: {'channel': '${advice.current!.channel}'},
        hasWhere: false,
      ),
    );
  }
  if (facts.onWifi && band == '2.4 GHz') {
    tips.add(
      const RouterTip('width24', RouterTipLevel.improve, setting: '20 MHz'),
    );
  } else if (facts.onWifi && band == '5 GHz') {
    tips.add(
      const RouterTip('width5', RouterTipLevel.improve, setting: '80 MHz'),
    );
  }

  final dns = facts.dnsMs;
  if (dns != null && dns > 60) {
    tips.add(
      RouterTip(
        'dns',
        RouterTipLevel.improve,
        values: {'ms': dns.toStringAsFixed(0)},
        setting: '1.1.1.1, 8.8.8.8',
      ),
    );
  }

  if (!facts.onMobile) {
    tips.add(
      facts.hasIpv6
          ? const RouterTip('ipv6On', RouterTipLevel.good, hasWhere: false)
          : const RouterTip('ipv6Off', RouterTipLevel.check),
    );
    switch (facts.ipAccess) {
      case IpAccessType.cgnatConfirmed ||
          IpAccessType.upstreamNatOrVpn ||
          IpAccessType.sharedLikely:
        tips.add(
          const RouterTip('cgnat', RouterTipLevel.check, hasWhere: false),
        );
      case IpAccessType.publicAtRouter || IpAccessType.directPublic:
        if (facts.ipStability == IpStability.dynamicDetected) {
          tips.add(const RouterTip('ddns', RouterTipLevel.check));
        }
      default:
        break;
    }
  }

  tips
    ..add(
      const RouterTip(
        'security',
        RouterTipLevel.check,
        setting: 'WPA2-PSK (AES) / WPA3',
      ),
    )
    ..add(const RouterTip('firmware', RouterTipLevel.check))
    ..add(const RouterTip('reboot', RouterTipLevel.check, hasWhere: false));

  final order = {for (var i = 0; i < tips.length; i++) tips[i]: i};
  tips.sort((a, b) {
    final level = a.level.index.compareTo(b.level.index);
    return level != 0 ? level : order[a]!.compareTo(order[b]!);
  });
  return tips;
}
