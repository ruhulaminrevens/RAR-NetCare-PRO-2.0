/// Internet providers that people in Bangladesh commonly use, kept inside
/// the app so suggestions work offline and nothing is sent anywhere.
///
/// The list names providers only. It makes no claim about which area each
/// one covers, so the app tells the user to confirm coverage with the
/// provider and offers a map search for their own city.
library;

enum KnownIspKind { broadband, mobile }

class KnownIsp {
  const KnownIsp(this.name, {this.kind = KnownIspKind.broadband});

  final String name;
  final KnownIspKind kind;
}

const bangladeshIsps = <KnownIsp>[
  KnownIsp('Link3 Technologies'),
  KnownIsp('Amber IT'),
  KnownIsp('Carnival Internet'),
  KnownIsp('BDCOM Online'),
  KnownIsp('Dot Internet'),
  KnownIsp('Triangle Services'),
  KnownIsp('Earth Telecommunication'),
  KnownIsp('Aamra Networks'),
  KnownIsp('Circle Network'),
  KnownIsp('ICC Communication'),
  KnownIsp('Sam Online'),
  KnownIsp('Information Solution Network (ISN)'),
  KnownIsp('Agni Systems'),
  KnownIsp('Mazeda Networks'),
  KnownIsp('BTCL Broadband'),
  KnownIsp('Grameenphone', kind: KnownIspKind.mobile),
  KnownIsp('Robi', kind: KnownIspKind.mobile),
  KnownIsp('Banglalink', kind: KnownIspKind.mobile),
  KnownIsp('Teletalk', kind: KnownIspKind.mobile),
];

String _key(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Whether [a] and [b] name the same provider, ignoring case, spaces,
/// punctuation and common words like "Limited".
bool sameIsp(String a, String b) {
  String core(String name) => _key(
    name.replaceAll(
      RegExp(
        r'\b(ltd|limited|pvt|private|bd|bangladesh|technologies|online|internet|communications?|networks?|services|systems)\b',
        caseSensitive: false,
      ),
      '',
    ),
  );
  final x = core(a);
  final y = core(b);
  if (x.isEmpty || y.isEmpty) return _key(a) == _key(b);
  return x == y || x.startsWith(y) || y.startsWith(x);
}

/// Suggestions for the "ISP name" field, best match first.
///
/// They are offered only when the connection is in Bangladesh, or when the
/// country is not known yet. Providers in [exclude] (already compared, or the
/// current one) are left out.
List<KnownIsp> ispSuggestions({
  String query = '',
  String? countryCode,
  Iterable<String> exclude = const [],
  int limit = 8,
}) {
  final country = countryCode?.trim().toUpperCase();
  if (country != null && country.isNotEmpty && country != 'BD') {
    return const [];
  }
  final skip = exclude.where((name) => name.trim().isNotEmpty).toList();
  final q = _key(query);
  final starts = <KnownIsp>[];
  final contains = <KnownIsp>[];
  for (final isp in bangladeshIsps) {
    if (skip.any((name) => sameIsp(name, isp.name))) continue;
    final k = _key(isp.name);
    if (q.isEmpty ||
        k.startsWith(q) ||
        isp.name
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .any((w) => _key(w).startsWith(q))) {
      starts.add(isp);
    } else if (k.contains(q)) {
      contains.add(isp);
    }
  }
  return [...starts, ...contains].take(limit).toList();
}

/// A map search for internet providers in [city], or near the user when the
/// city is not known.
Uri ispMapSearch(String? city) {
  final place = city?.trim();
  final query = place == null || place.isEmpty
      ? 'internet service provider near me'
      : 'internet service provider in $place';
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': query,
  });
}
