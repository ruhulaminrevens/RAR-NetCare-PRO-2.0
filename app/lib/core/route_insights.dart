import 'dart:io';

/// One line of a route trace: the hop number, who answered and how fast.
class TraceHop {
  const TraceHop(this.index, this.address, this.ms);

  final int index;

  /// The address that answered, or null when the hop stayed silent.
  final String? address;

  /// The fastest reply time for this hop, in milliseconds.
  final double? ms;
}

final _leading = RegExp(r'^\s*(\d{1,2})\s');
final _time = RegExp(r'(<)?\s*(\d+(?:\.\d+)?)\s*ms', caseSensitive: false);

/// Reads one line of Android ping-trace or Windows tracert output.
TraceHop? parseTraceLine(String line) {
  final number = _leading.firstMatch(line);
  if (number == null) return null;
  final index = int.parse(number.group(1)!);
  String? address;
  for (final token in line.trim().split(RegExp(r'\s+')).skip(1)) {
    final cleaned = token.replaceAll(RegExp(r'^\[|\]$'), '');
    final parsed = InternetAddress.tryParse(cleaned);
    if (parsed != null) address = parsed.address;
  }
  double? fastest;
  for (final match in _time.allMatches(line)) {
    final value = match.group(1) != null ? 0.5 : double.parse(match.group(2)!);
    if (fastest == null || value < fastest) fastest = value;
  }
  return TraceHop(index, address, address == null ? null : fastest);
}

/// Reads every hop from trace output, which may come one hop per entry or as
/// one block of text.
List<TraceHop> parseTrace(Iterable<String> output) => [
  for (final chunk in output)
    for (final line in chunk.split('\n'))
      if (parseTraceLine(line) case final hop?) hop,
];

/// Where a hop sits on the way out.
enum HopZone { home, carrierNat, internet, silent }

HopZone hopZone(String? address) {
  if (address == null) return HopZone.silent;
  final parsed = InternetAddress.tryParse(address);
  if (parsed == null) return HopZone.silent;
  if (parsed.type == InternetAddressType.IPv4) {
    final parts = address.split('.').map(int.parse).toList();
    final a = parts[0];
    final b = parts[1];
    if (a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 169 && b == 254) ||
        a == 127) {
      return HopZone.home;
    }
    if (a == 100 && b >= 64 && b <= 127) return HopZone.carrierNat;
    return HopZone.internet;
  }
  final lower = address.toLowerCase();
  if (parsed.isLinkLocal ||
      parsed.isLoopback ||
      lower.startsWith('fc') ||
      lower.startsWith('fd')) {
    return HopZone.home;
  }
  return HopZone.internet;
}

/// The first place where the delay rises sharply between two answering hops.
class DelayJump {
  const DelayJump(this.hop, this.added);

  final int hop;
  final double added;
}

DelayJump? biggestJump(List<TraceHop> hops, {double threshold = 30}) {
  DelayJump? jump;
  double? previous;
  for (final hop in hops) {
    final ms = hop.ms;
    if (ms == null) continue;
    if (previous != null) {
      final added = ms - previous;
      if (added >= threshold && (jump == null || added > jump.added)) {
        jump = DelayJump(hop.index, added);
      }
    }
    previous = ms;
  }
  return jump;
}

/// Who runs an internet address, from a free IP lookup.
class IpOwner {
  const IpOwner({this.asn, this.organization, this.countryCode, this.city});

  final int? asn;
  final String? organization;
  final String? countryCode;
  final String? city;
}

/// Where a service's server sits compared with your own connection.
enum ServerPlace { insideIsp, inCountry, abroad, unknown }

ServerPlace serverPlace({
  required IpOwner? owner,
  required int? homeAsn,
  required String? homeCountry,
}) {
  if (owner == null) return ServerPlace.unknown;
  if (homeAsn != null && owner.asn == homeAsn) return ServerPlace.insideIsp;
  final country = owner.countryCode?.toUpperCase();
  if (country == null || homeCountry == null) return ServerPlace.unknown;
  return country == homeCountry.toUpperCase()
      ? ServerPlace.inCountry
      : ServerPlace.abroad;
}
