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
