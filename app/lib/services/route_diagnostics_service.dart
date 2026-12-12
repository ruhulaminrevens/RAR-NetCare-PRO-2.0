import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ProviderEndpoint {
  const ProviderEndpoint(this.name, this.host);
  final String name;
  final String host;

  static const samples = [
    ProviderEndpoint('Google', 'www.google.com'),
    ProviderEndpoint('Facebook', 'www.facebook.com'),
    ProviderEndpoint('Netflix', 'www.netflix.com'),
    ProviderEndpoint('Akamai', 'www.akamai.com'),
    ProviderEndpoint('CloudFront', 'd1.awsstatic.com'),
    ProviderEndpoint('Microsoft', 'www.microsoft.com'),
    ProviderEndpoint('Apple', 'www.apple.com'),
  ];
}

class ProviderReading {
  const ProviderReading(this.endpoint, this.addresses, this.latencyMs);
  final ProviderEndpoint endpoint;
  final List<String> addresses;
  final double? latencyMs;
}

class RouteDiagnosticsService {
  Process? _process;
  int _generation = 0;

  void cancelRoute() {
    _generation++;
    _process?.kill();
  }

  static bool validDestination(String input) {
    final host = input.trim();
    if (InternetAddress.tryParse(host) != null) return true;
    if (host.length > 253) return false;
    return RegExp(
      r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*\.?$',
      caseSensitive: false,
    ).hasMatch(host);
  }

  Future<List<ProviderReading>> checkProviders() => Future.wait(
    ProviderEndpoint.samples.map((endpoint) async {
      try {
        final addresses = await InternetAddress.lookup(endpoint.host)
            .timeout(const Duration(seconds: 4));
        final address = _preferredAddress(addresses);
        final watch = Stopwatch()..start();
        double? latency;
        try {
          final socket = await Socket.connect(
            address,
            443,
            timeout: const Duration(seconds: 3),
          );
          socket.destroy();
          latency = watch.elapsedMicroseconds / 1000;
        } on SocketException {
          // A DNS response can still be shown if the TCP connection fails.
        }
        return ProviderReading(
          endpoint,
          addresses.map((entry) => entry.address).toSet().take(4).toList(),
          latency,
        );
      } on Exception {
        return ProviderReading(endpoint, const [], null);
      }
    }),
  );

  Future<String> trace(
    String destination, {
    required void Function(String) onHop,
  }) async {
    final host = destination.trim();
    if (!validDestination(host))
      throw const FormatException('Invalid destination');
    cancelRoute();
    final generation = _generation;
    final literal = InternetAddress.tryParse(host);
    final address =
        literal ??
        _preferredAddress(
          await InternetAddress.lookup(host)
              .timeout(const Duration(seconds: 5)),
        );
    if (generation != _generation) return '';
    if (Platform.isWindows) {
      final result = await _run(
        'tracert.exe',
        ['-d', '-h', '16', '-w', '850', address.address],
        const Duration(seconds: 55),
        generation,
      );
      return result.trim();
    }
    if (!Platform.isAndroid || address.type != InternetAddressType.IPv4) {
      throw const SocketException('Route unavailable on this device/address');
    }
    final lines = <String>[];
    final from = RegExp(
      r'\bfrom\s+([0-9]+(?:\.[0-9]+){3})(?=[\s:]|$)',
      caseSensitive: false,
    );
    final time = RegExp(r'time[=<]\s*([0-9.]+)\s*ms', caseSensitive: false);
    for (var hop = 1; hop <= 16 && generation == _generation; hop++) {
      final result = await _run(
        '/system/bin/ping',
        ['-n', '-c', '1', '-W', '1', '-t', '$hop', address.address],
        const Duration(seconds: 2),
        generation,
      );
      if (generation != _generation) return '';
      if (RegExp(
        'not permitted|permission denied|invalid option|unknown option',
        caseSensitive: false,
      ).hasMatch(result)) {
        throw const SocketException('Android ICMP unavailable');
      }
      final reply = from.firstMatch(result)?.group(1);
      final delay = time.firstMatch(result)?.group(1);
      final line =
          '$hop     ${reply ?? '*'}${delay == null ? '' : '     $delay ms'}';
      lines.add(line);
      onHop(line);
      if (reply == address.address && delay != null) break;
    }
    return lines.join('\n');
  }

  InternetAddress _preferredAddress(List<InternetAddress> addresses) {
    if (addresses.isEmpty) throw const SocketException('No DNS addresses');
    return addresses.firstWhere(
      (address) => address.type == InternetAddressType.IPv4,
      orElse: () => addresses.first,
    );
  }

  Future<String> _run(
    String command,
    List<String> args,
    Duration timeout,
    int generation,
  ) async {
    final process = await Process.start(command, args, runInShell: false);
    if (generation != _generation) {
      process.kill();
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      return '';
    }
    _process = process;
    final standard = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    final errors = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    try {
      await process.exitCode.timeout(
        timeout,
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      final output = await Future.wait([standard, errors])
          .timeout(const Duration(seconds: 2), onTimeout: () => ['', '']);
      return output.join('\n');
    } finally {
      if (identical(_process, process)) _process = null;
    }
  }
}
