import 'package:flutter_test/flutter_test.dart';
import 'package:netcare_pro/vpn_observation.dart';

void main() {
  test('distinguishes a tailnet connection from an active internet exit node', () {
    expect(parseTailscaleObservation('{"BackendState":"Running"}'),
        VpnObservation.tailscaleNoExit);
    expect(
      parseTailscaleObservation(
        '{"BackendState":"Running","ExitNodeStatus":{"Online":true}}',
      ),
      VpnObservation.tailscaleExit,
    );
    expect(VpnObservation.tailscaleNoExit.comparisonSide, isFalse);
    expect(VpnObservation.tailscaleExit.comparisonSide, isTrue);
  });

  test('unavailable VPN state cannot become a baseline', () {
    for (final output in [
      'invalid JSON',
      '{"BackendState":"NeedsLogin"}',
      '{"BackendState":"Running","ExitNodeStatus":{"Online":false}}',
    ]) {
      expect(parseTailscaleObservation(output).comparisonSide, isNull);
    }
  });
}
