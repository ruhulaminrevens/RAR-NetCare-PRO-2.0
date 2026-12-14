/// Wi-Fi band and channel helpers, and a simple planner that finds the
/// least crowded channel from a scan of nearby access points.
library;

String? wifiBand(int? mhz) {
  if (mhz == null) return null;
  if (mhz >= 2400 && mhz <= 2500) return '2.4 GHz';
  if (mhz >= 4900 && mhz < 5925) return '5 GHz';
  if (mhz >= 5925 && mhz <= 7125) return '6 GHz';
  return null;
}

int? wifiChannel(int? mhz) {
  if (mhz == null) return null;
  if (mhz == 2484) return 14;
  if (mhz == 5935) return 2;
  if (mhz >= 2412 && mhz <= 2472 && (mhz - 2407) % 5 == 0) {
    return (mhz - 2407) ~/ 5;
  }
  if (mhz >= 4910 && mhz <= 4980 && mhz % 5 == 0) {
    return (mhz - 4000) ~/ 5;
  }
  if (mhz >= 5005 && mhz < 5925 && mhz % 5 == 0) {
    return (mhz - 5000) ~/ 5;
  }
  if (mhz >= 5955 && mhz <= 7115 && mhz % 5 == 0) {
    return (mhz - 5950) ~/ 5;
  }
  return null;
}

/// One access point as the planner sees it.
class ChannelSignal {
  const ChannelSignal({
    required this.channel,
    required this.rssi,
    this.label,
    this.connected = false,
  });

  final int channel;
  final int rssi;
  final String? label;
  final bool connected;
}

/// How crowded one channel is.
class ChannelLoad {
  const ChannelLoad(this.channel, this.score, this.networks);

  final int channel;

  /// Weighted crowding: strong neighbours count more than faint ones.
  final double score;

  /// Networks that share or overlap the channel.
  final int networks;
}

/// The planner's advice for one band.
class ChannelAdvice {
  const ChannelAdvice({
    required this.band,
    required this.loads,
    required this.best,
    this.current,
  });

  final String band;

  /// Load on each channel worth choosing, in channel order.
  final List<ChannelLoad> loads;
  final ChannelLoad best;

  /// Load on the channel the phone is connected to, when it's in this band.
  final ChannelLoad? current;

  /// True when moving would clearly cut the crowding.
  bool get shouldMove =>
      current != null &&
      current!.channel != best.channel &&
      current!.score - best.score >= 0.8;
}

/// The channels a home router usually offers. 5 GHz leaves out the radar
/// (DFS) channels, which not every router or country allows.
const _candidates = {
  '2.4 GHz': [1, 6, 11],
  '5 GHz': [36, 40, 44, 48, 149, 153, 157, 161, 165],
};

double _weight(int rssi) {
  if (rssi >= -60) return 1;
  if (rssi >= -75) return 0.6;
  return 0.3;
}

/// How much a neighbour on [other] gets in the way of [channel].
double channelOverlap(String band, int channel, int other) {
  final gap = (channel - other).abs();
  if (band == '2.4 GHz') {
    // A 20 MHz signal spreads about two channels either side.
    return gap >= 5 ? 0 : (5 - gap) / 5;
  }
  if (gap == 0) return 1;
  // Routers often use 80 MHz blocks on 5 GHz, so a neighbour in the same
  // block of four channels still competes for air time.
  int block(int value) =>
      value >= 149 ? (value - 149) ~/ 16 + 100 : (value - 36) ~/ 16;
  return block(channel) == block(other) && gap < 16 ? 0.5 : 0;
}

/// Works out the least crowded channel for [band], or null when the band has
/// no channels to suggest or the scan saw nothing in it.
ChannelAdvice? planChannels(
  String band,
  List<ChannelSignal> signals, {
  int? currentChannel,
}) {
  final candidates = _candidates[band];
  if (candidates == null || signals.isEmpty) return null;
  ChannelLoad loadOf(int channel) {
    var score = 0.0;
    var networks = 0;
    for (final signal in signals) {
      if (signal.connected) continue;
      final overlap = channelOverlap(band, channel, signal.channel);
      if (overlap == 0) continue;
      score += overlap * _weight(signal.rssi);
      networks++;
    }
    return ChannelLoad(
      channel,
      double.parse(score.toStringAsFixed(2)),
      networks,
    );
  }

  final loads = [for (final channel in candidates) loadOf(channel)];
  final best = loads.reduce((a, b) => b.score < a.score ? b : a);
  return ChannelAdvice(
    band: band,
    loads: loads,
    best: best,
    current: currentChannel == null ? null : loadOf(currentChannel),
  );
}
