import '../models/ip_intelligence.dart';
import '../models/network_profile.dart';
import 'app_strings.dart';

/// Plain-language labels for connection facts, shared by every screen.
String connectionLabel(AppStrings strings, NetworkSnapshot? snapshot) {
  final kinds = snapshot?.connectionKinds ?? const <ConnectionKind>[];
  final labels = <String>[];
  for (final kind in kinds) {
    final label = switch (kind) {
      ConnectionKind.wifi => strings.t('wifi'),
      ConnectionKind.mobile => strings.t('mobileData'),
      ConnectionKind.ethernet => strings.t('ethernet'),
      ConnectionKind.vpn => strings.t('vpn'),
      ConnectionKind.bluetooth => 'Bluetooth',
      ConnectionKind.other => strings.t('otherConnection'),
      ConnectionKind.none => strings.t('noConnection'),
    };
    if (!labels.contains(label)) labels.add(label);
  }
  return labels.isEmpty ? strings.t('unknown') : labels.join(' + ');
}

String ipAccessLabel(AppStrings strings, IpAccessType? type) {
  return switch (type) {
    IpAccessType.directPublic => strings.t('directPublic'),
    IpAccessType.publicAtRouter => strings.t('publicAtRouter'),
    IpAccessType.cgnatConfirmed => strings.t('cgnatConfirmed'),
    IpAccessType.sharedLikely => strings.t('sharedLikely'),
    IpAccessType.upstreamNatOrVpn => strings.t('upstreamNatOrVpn'),
    IpAccessType.natUnverified => strings.t('natUnverified'),
    _ => strings.t('unknown'),
  };
}

String ipStabilityLabel(AppStrings strings, NetworkSnapshot? snapshot) {
  final observation = snapshot?.ipObservation;
  final count = observation?.observationCount;
  if (snapshot?.isMobile == true) {
    final base = observation?.everChanged == true
        ? strings.t('mobileCarrierChanged')
        : strings.t('mobileCarrierStatus');
    return count != null && count > 1 ? '$base ($count checks)' : base;
  }
  final type = snapshot?.ipStability;
  final base = switch (type) {
    IpStability.firstObservation => strings.t('firstObservation'),
    IpStability.stableObserved => strings.t('stableObserved'),
    IpStability.dynamicDetected => strings.t('dynamicDetected'),
    _ => strings.t('unknown'),
  };
  return count != null && count > 1 ? '$base ($count checks)' : base;
}

/// A short "does the IP change" answer that fits a stat tile, with the
/// number of checks as a separate caption.
(String, String?) ipStabilityShort(
  AppStrings strings,
  NetworkSnapshot? snapshot,
) {
  final count = snapshot?.ipObservation?.observationCount;
  final caption = count != null && count > 1
      ? strings.t('ipChecksCount').replaceAll('{n}', '$count')
      : null;
  if (snapshot?.isMobile == true) {
    return (strings.t('ipChangeCarrier'), caption);
  }
  final key = switch (snapshot?.ipStability) {
    IpStability.firstObservation => 'ipChangeFirst',
    IpStability.stableObserved => 'ipChangeSame',
    IpStability.dynamicDetected => 'ipChangeYes',
    _ => 'unknown',
  };
  return (strings.t(key), caption);
}

/// What the user's IP means in plain terms: their own public address, one
/// shared with other customers, or not yet known.
enum IpVerdict { dedicated, publicDynamic, publicNew, shared, mobile, unknown }

IpVerdict ipVerdict(NetworkSnapshot? snapshot) {
  if (snapshot == null || snapshot.publicInfo == null) {
    return IpVerdict.unknown;
  }
  if (snapshot.isMobile) return IpVerdict.mobile;
  return switch (snapshot.ipAccessType) {
    IpAccessType.directPublic ||
    IpAccessType.publicAtRouter => switch (snapshot.ipStability) {
      IpStability.stableObserved => IpVerdict.dedicated,
      IpStability.dynamicDetected => IpVerdict.publicDynamic,
      IpStability.firstObservation => IpVerdict.publicNew,
    },
    IpAccessType.cgnatConfirmed ||
    IpAccessType.upstreamNatOrVpn ||
    IpAccessType.sharedLikely => IpVerdict.shared,
    _ => IpVerdict.unknown,
  };
}
