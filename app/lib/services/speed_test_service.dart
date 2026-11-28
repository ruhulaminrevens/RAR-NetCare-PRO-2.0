import '../measurement.dart';
import '../models/ip_intelligence.dart';
import '../models/speed_test_result.dart';

enum SpeedTestMode {
  quick(1),
  balanced(4),
  deep(8);

  const SpeedTestMode(this.size);
  final int size;

  Target forTarget(Target target) =>
      target.isPublic ? Target.live(target.origin, target.token, size) : target;
}

class SpeedTestCancelled implements Exception {}

class SpeedTestService {
  Measurement? _active;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _active?.cancel();
  }

  Future<SpeedTestResult> run({
    required SpeedTestMode mode,
    required Target target,
    required void Function(Stage stage) onStage,
    String? localIp,
    String? gateway,
    PublicIpInfo? publicInfo,
    String? connectionType,
    String? ipAccessType,
    String? ipStability,
  }) async {
    _cancelled = false;
    final run = Measurement(mode.forTarget(target), onStage);
    _active = run;
    try {
      final report = await run.run();
      if (_cancelled) throw SpeedTestCancelled();
      final probes = report.idle;
      final attempts = probes.successful + probes.failed;
      return SpeedTestResult(
        timestamp: report.time,
        mode: report.demo
            ? 'local_demo'
            : target.isPublic
            ? mode.name
            : 'custom_https',
        downloadMbps: report.download.value,
        uploadMbps: report.upload.value,
        pingMs: probes.value,
        jitterMs: probes.jitter,
        packetLossPercent: attempts == 0
            ? null
            : probes.failed * 100 / attempts,
        publicInfo: report.demo ? null : publicInfo,
        server: report.demo
            ? 'Local demo'
            : target.isPublic
            ? 'Cloudflare edge'
            : target.origin?.host,
        localIp: localIp,
        gateway: gateway,
        connectionType: report.demo ? null : connectionType,
        ipAccessType: ipAccessType,
        ipStability: ipStability,
        downloadBytes: report.download.bytes,
        uploadBytes: report.upload.bytes,
        downloadDurationMs: report.download.duration.round(),
        uploadDurationMs: report.upload.duration.round(),
        measurement: report.json,
      );
    } on Exception {
      if (_cancelled) throw SpeedTestCancelled();
      rethrow;
    } finally {
      _active = null;
    }
  }
}
