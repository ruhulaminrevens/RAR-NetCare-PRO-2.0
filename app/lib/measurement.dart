import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const mib = 1024 * 1024;

enum Stage {
  connecting('Connecting', .08),
  idle('Sampling idle latency', .25),
  download('Measuring download', .48),
  upload('Measuring upload', .78);

  const Stage(this.label, this.progress);
  final String label;
  final double progress;
}

class Target {
  const Target.demo() : origin = null, token = '', size = 1;
  const Target.live(this.origin, this.token, this.size);

  static Target startup() {
    const configured = String.fromEnvironment(
      'NETCARE_DEFAULT_ORIGIN',
      defaultValue: 'https://netcare-public.sunmark.workers.dev',
    );
    return Target.live(
      parseOrigin(configured) ??
          Uri.https('netcare-public.sunmark.workers.dev'),
      '',
      8,
    );
  }

  final Uri? origin;
  final String token;
  final int size;
  bool get isDemo => origin == null;
  bool get isPublic => origin == startup().origin;

  static Uri? parseOrigin(String value) {
    final candidate = Uri.tryParse(value.trim());
    if (candidate == null ||
        candidate.scheme != 'https' ||
        !candidate.hasAuthority ||
        candidate.host.isEmpty ||
        candidate.authority.contains('@') ||
        candidate.hasQuery ||
        candidate.hasFragment ||
        (candidate.path.isNotEmpty && candidate.path != '/') ||
        candidate.port < 1 ||
        candidate.port > 65535) {
      return null;
    }
    return Uri(
      scheme: 'https',
      host: candidate.host,
      port: candidate.hasPort ? candidate.port : null,
    );
  }

  static bool validToken(String value) =>
      value.isEmpty || RegExp(r'^[a-zA-Z0-9._~+/=-]{32,256}$').hasMatch(value);
}

class Reading {
  const Reading(this.value, this.bytes, this.duration);

  factory Reading.decode(Map<String, dynamic> json) => Reading(
    (json['mbps'] as num?)?.toDouble(),
    json['bytes'] as int,
    (json['duration_ms'] as num).toDouble(),
  );

  final double? value;
  final int bytes;
  final double duration;
}

class Probe {
  const Probe(this.value, this.successful, this.failed, {this.jitter});
  factory Probe.decode(Map<String, dynamic> json) => Probe(
    (json['median_ms'] as num?)?.toDouble(),
    json['successful_probes'] as int,
    json['failed_probes'] as int,
    jitter: (json['jitter_ms'] as num?)?.toDouble(),
  );
  final double? value;
  final int successful;
  final int failed;
  final double? jitter;
}

class Report {
  Report(this.json, this.demo, this.engine) : time = DateTime.now();

  final Map<String, dynamic> json;
  final bool demo;
  final String engine;
  final DateTime time;
  Reading get download => Reading.decode(json['download']);
  Reading get upload => Reading.decode(json['upload']);
  Probe get idle => _probe('idle');
  Probe get downloadLoad => _probe('during_download_request');
  Probe get uploadLoad => _probe('during_upload_request');
  Probe _probe(String name) =>
      Probe.decode(json['https_or_loopback_http_latency'][name]);
  String get endpoint => json['endpoint'] as String;

  String export() => const JsonEncoder.withIndent('  ').convert({
    ...json,
    'completed_at_utc': time.toUtc().toIso8601String(),
    'mode': demo ? 'local_demo' : 'live_https',
    'engine': engine,
  });
}

class MeasurementError implements Exception {
  const MeasurementError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Measurement {
  Measurement(this.target, this.onStage);

  final Target target;
  final void Function(Stage stage) onStage;
  final _transfer = _client();
  final _probes = _client();
  Process? _process;
  DemoEndpoint? _demo;
  bool _cancelled = false;

  static HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..autoUncompress = false
    ..findProxy = (_) => 'DIRECT';

  void cancel() {
    _cancelled = true;
    _process?.kill();
    _transfer.close(force: true);
    _probes.close(force: true);
  }

  void _check() {
    if (_cancelled) throw const MeasurementError('Test cancelled.');
  }

  Future<Report> run() async {
    try {
      onStage(Stage.connecting);
      final targetOrigin = target.origin;
      final Uri origin;
      if (targetOrigin == null) {
        _demo = await DemoEndpoint.start();
        origin = _demo!.origin;
      } else {
        origin = targetOrigin;
      }
      _check();
      if (Platform.isWindows) return await _runWindows(origin);
      return await _runDart(origin);
    } on TimeoutException {
      _check();
      throw const MeasurementError('The endpoint did not respond in time.');
    } on HandshakeException {
      _check();
      throw const MeasurementError(
        'The endpoint certificate could not be verified.',
      );
    } on SocketException {
      _check();
      throw const MeasurementError('The endpoint could not be reached.');
    } finally {
      _transfer.close(force: true);
      _probes.close(force: true);
      await _demo?.close();
    }
  }

  Future<Report> _runWindows(Uri origin) async {
    final binary = File.fromUri(
      File(Platform.resolvedExecutable).uri.resolve('netcare-pro.exe'),
    ).path;
    final process = await Process.start(
      binary,
      ['$origin', '${target.size}'],
      environment: {
        'NETCARE_ENDPOINT_TOKEN': target.token,
        'NETCARE_CA_FILE': '',
        'NETCARE_PROGRESS': '1',
      },
    );
    _process = process;
    if (_cancelled) process.kill();
    final errors = <String>[];
    final stderrDone = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) {
          for (final stage in Stage.values) {
            if (line == 'stage=${stage.name}') {
              if (!_cancelled) onStage(stage);
              return;
            }
          }
          errors.add(line);
        });
    final output = await process.stdout.transform(utf8.decoder).join();
    await stderrDone;
    final result = await process.exitCode;
    _check();
    if (result != 0) {
      throw MeasurementError(
        errors.isEmpty ? 'Measurement did not complete.' : errors.join('\n'),
      );
    }
    return Report(jsonDecode(output), target.isDemo, 'C++20');
  }

  Future<HttpClientRequest> _request(
    HttpClient client,
    String method,
    Uri endpoint,
  ) async {
    _check();
    final request = await client.openUrl(method, endpoint);
    request.followRedirects = false;
    request.headers.set('Accept-Encoding', 'identity');
    request.headers.set('Cache-Control', 'no-store');
    if (target.token.isNotEmpty && endpoint.scheme == 'https') {
      request.headers.set('Authorization', 'Bearer ${target.token}');
    }
    return request;
  }

  static void _status(HttpClientResponse response, int status) {
    if (response.statusCode != status) {
      throw MeasurementError(
        response.statusCode == 401
            ? 'The endpoint rejected the access token.'
            : response.statusCode == 429
            ? 'Public test limit reached. Try again later.'
            : 'Unexpected HTTP status ${response.statusCode}.',
      );
    }
    final encodings = response.headers['content-encoding'];
    if (encodings != null &&
        (encodings.length != 1 || encodings.single != 'identity')) {
      throw const MeasurementError(
        'The endpoint returned a compressed response.',
      );
    }
  }

  Future<double> _ping(Uri origin) async {
    final timer = Stopwatch()..start();
    final request = await _request(_probes, 'GET', origin.resolve('/probe'));
    final response = await request.close();
    try {
      _status(response, 204);
    } finally {
      await response.drain<void>();
    }
    return timer.elapsedMicroseconds / 1000;
  }

  Future<Map<String, dynamic>> _runMobileTransfer(
    Uri origin,
    bool upload,
    int bytes,
  ) async {
    final clientTimer = Stopwatch()..start();
    final request = await _request(
      _transfer,
      upload ? 'POST' : 'GET',
      origin.resolve(upload ? '/upload' : '/download?bytes=$bytes'),
    );
    if (upload) {
      request.contentLength = bytes;
      request.headers.contentType = ContentType.binary;
      final block = _payload();
      await request.addStream(_chunks(block, bytes));
    }
    final response = await request.close();
    _status(response, 200);
    int received = 0;
    int measurementBytes;
    int duration;
    var basis = 'client_first_to_last_body_chunk';
    if (upload) {
      final ack = BytesBuilder();
      await for (final chunk in response) {
        if (ack.length + chunk.length > 128) {
          throw const MeasurementError('Invalid upload confirmation.');
        }
        ack.add(chunk);
      }
      final responseText = utf8.decode(ack.takeBytes(), allowMalformed: true);
      final clientAck = RegExp(r'^netcare-v2 ([0-9]+) client-window\n$')
          .firstMatch(responseText);
      final serverAck = RegExp(r'^netcare-v1 ([0-9]+) ([0-9]+)\n$')
          .firstMatch(responseText);
      received = int.tryParse((clientAck ?? serverAck)?.group(1) ?? '') ?? 0;
      if (clientAck != null) {
        duration = clientTimer.elapsedMicroseconds;
        basis = 'client_request_window_receipt_verified';
      } else {
        duration = int.tryParse(serverAck?.group(2) ?? '') ?? 0;
        basis = 'server_receive_window';
      }
      if (received != bytes || duration < 1 || duration > 30000000) {
        throw const MeasurementError(
          'The server did not confirm the full upload.',
        );
      }
      measurementBytes = received;
    } else {
      Stopwatch? timer;
      var first = 0;
      var last = 0;
      await for (final chunk in response) {
        _check();
        if (chunk.isEmpty) continue;
        if (timer == null) {
          first = chunk.length;
          timer = Stopwatch()..start();
        }
        received += chunk.length;
        last = timer.elapsedMicroseconds;
        if (received > bytes) break;
      }
      if (received != bytes) {
        throw const MeasurementError('The download byte count did not match.');
      }
      measurementBytes = received - first;
      duration = last;
    }
    return {
      'bytes': received,
      'measurement_bytes': measurementBytes,
      'duration_ms': duration / 1000,
      'basis': basis,
      'mbps': duration < 100000 ? null : measurementBytes * 8 / duration,
    };
  }

  Future<Map<String, dynamic>> _sample(
    Uri origin, {
    required bool Function() active,
    int? attempts,
  }) async {
    var failed = 0;
    final samples = <double>[];
    for (
      var count = 0;
      active() && (attempts == null || count < attempts);
      count++
    ) {
      double? value;
      final interval = Future<void>.delayed(const Duration(milliseconds: 100));
      try {
        value = await _ping(origin).timeout(const Duration(milliseconds: 800));
      } on Exception {
        _check();
      }
      if (!active()) break;
      if (value == null) {
        failed++;
      } else {
        samples.add(value);
      }
      if (attempts == null || count + 1 < attempts) await interval;
    }
    double? median(List<double> values) {
      if (values.isEmpty) return null;
      values.sort();
      return (values[(values.length - 1) ~/ 2] + values[values.length ~/ 2]) /
          2;
    }

    final length = samples.length;
    final differences = [
      for (var i = 1; i < length; i++) (samples[i] - samples[i - 1]).abs(),
    ];
    return {
      'successful_probes': length,
      'failed_probes': failed,
      'median_ms': length < 3 ? null : median(samples),
      'jitter_ms': length < 3 ? null : median(differences),
    };
  }

  Future<Report> _runDart(Uri origin) async {
    await _ping(origin).timeout(const Duration(seconds: 5));
    onStage(Stage.idle);
    final idle = await _sample(origin, active: () => !_cancelled, attempts: 7);
    final bytes = target.size * mib;

    Future<({Map<String, dynamic> transfer, Map<String, dynamic> probes})>
    measure(Stage stage, bool upload) async {
      _check();
      onStage(stage);
      var active = true;
      final samples = _sample(origin, active: () => active && !_cancelled);
      try {
        final transfer = await _runMobileTransfer(
          origin,
          upload,
          bytes,
        ).timeout(const Duration(seconds: 30));
        active = false;
        return (transfer: transfer, probes: await samples);
      } finally {
        active = false;
        await samples;
      }
    }

    final download = await measure(Stage.download, false);
    final upload = await measure(Stage.upload, true);
    return Report(
      {
        'schema_version': 1,
        'endpoint': '$origin',
        'http_version': '1.1',
        'streams_per_direction': 1,
        'payload_budget_bytes_per_direction': bytes,
        'download': download.transfer,
        'upload': upload.transfer,
        'https_or_loopback_http_latency': {
          'idle': idle,
          'during_download_request': download.probes,
          'during_upload_request': upload.probes,
        },
      },
      target.isDemo,
      'Dart HTTP',
    );
  }
}

Uint8List _payload() {
  final random = Random(7127);
  return Uint8List.fromList(
    List.generate(64 * 1024, (_) => random.nextInt(256)),
  );
}

Stream<List<int>> _chunks(Uint8List block, int bytes) async* {
  for (var remaining = bytes; remaining > 0; remaining -= block.length) {
    yield Uint8List.sublistView(block, 0, min(remaining, block.length));
  }
}

class DemoEndpoint {
  DemoEndpoint(this._server);
  final HttpServer _server;
  Uri get origin => Uri(scheme: 'http', host: '127.0.0.1', port: _server.port);

  static Future<DemoEndpoint> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final demo = DemoEndpoint(server);
    final block = _payload();
    server.listen((request) {
      unawaited(demo._handle(request, block));
    });
    return demo;
  }

  Future<void> close() async => _server.close(force: true);

  Future<void> _handle(HttpRequest request, Uint8List block) async {
    final response = request.response;
    response.headers.set('Cache-Control', 'no-store');
    try {
      if (request.method == 'GET' && request.uri.path == '/probe') {
        response.statusCode = 204;
      } else if (request.method == 'GET' &&
          request.uri.path == '/download' &&
          request.uri.queryParameters['bytes'] == '$mib') {
        response.contentLength = mib;
        response.bufferOutput = false;
        await for (final chunk in _chunks(block, mib)) {
          response.add(chunk);
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 31));
        }
      } else if (request.method == 'POST' &&
          request.uri.path == '/upload' &&
          request.contentLength == mib) {
        var received = 0;
        final timer = Stopwatch()..start();
        await for (final chunk in request) {
          received += chunk.length;
          await Future<void>.delayed(
            Duration(microseconds: chunk.length * 1000000 ~/ (2 * mib)),
          );
        }
        if (received == mib) {
          final reply = utf8.encode(
            'netcare-v1 $received ${timer.elapsedMicroseconds}\n',
          );
          response.contentLength = reply.length;
          response.add(reply);
        } else {
          response.statusCode = 400;
        }
      } else {
        response.statusCode = 404;
      }
      await response.close();
    } on Exception {
      // A cancelled run may close the socket while a demo response is streaming.
    }
  }
}
