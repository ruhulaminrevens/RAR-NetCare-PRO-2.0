import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/ip_intelligence.dart';

/// Asks the home router for its own internet (WAN) address, so the app can
/// tell a real public IP from a shared carrier-grade NAT one without the user
/// typing anything.
///
/// Two standard, free protocols are tried, both only on the local network:
/// NAT-PMP (RFC 6886) and UPnP Internet Gateway Device. Many routers support
/// at least one; when neither answers the result is `null` and the app falls
/// back to the address the user can type in from the router admin page.
/// What the router said about itself.
class RouterInfo {
  const RouterInfo({this.wanIp, this.vendor, this.model});

  final String? wanIp;
  final String? vendor;
  final String? model;

  /// A short name to show, like "TP-Link Archer C6".
  String? get name {
    final maker = vendor;
    final product = model;
    if (maker == null) return product;
    if (product == null) return maker;
    return product.toLowerCase().startsWith(maker.toLowerCase())
        ? product
        : '$maker $product';
  }

  bool get isTpLink => '${vendor ?? ''} ${model ?? ''}'.toLowerCase().contains(
    RegExp(r'tp-?link|archer|deco'),
  );
}

class RouterWanService {
  const RouterWanService({this.timeout = const Duration(milliseconds: 1800)});

  final Duration timeout;

  Future<RouterInfo?> discover({required String? gateway}) async {
    final host = gateway?.trim();
    if (host == null || !isPrivateIpv4(host)) return null;
    final results = await Future.wait([
      _safe(() => _natPmp(host)),
      _safe(() => _upnp(host)),
    ]);
    final natPmp = results[0] as String?;
    final upnp = results[1] as RouterInfo?;
    var vendor = upnp?.vendor;
    var model = upnp?.model;
    if (vendor == null && model == null) {
      final page = await _safe(
        () => localHttp(
          Uri(scheme: 'http', host: host, path: '/'),
          timeout: timeout,
          includeHeaders: true,
          anyStatus: true,
        ),
      );
      final guess = page == null ? null : routerFromAdminPage(page);
      vendor = guess?.vendor;
      model = guess?.model;
    }
    final wan = natPmp ?? upnp?.wanIp;
    if (wan == null && vendor == null && model == null) return null;
    return RouterInfo(wanIp: wan, vendor: vendor, model: model);
  }

  Future<T?> _safe<T>(Future<T?> Function() run) async {
    try {
      return await run().timeout(timeout * 2, onTimeout: () => null);
    } on Object {
      return null;
    }
  }

  Future<String?> _natPmp(String gateway) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final completer = Completer<String?>();
    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null || datagram.address.address != gateway) return;
      final ip = parseNatPmpExternalAddress(datagram.data);
      if (ip != null && !completer.isCompleted) completer.complete(ip);
    });
    try {
      final target = InternetAddress(gateway);
      socket.send(const [0, 0], target, 5351);
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      await subscription.cancel();
      socket.close();
    }
  }

  Future<RouterInfo?> _upnp(String gateway) async {
    final location = await _ssdpLocation(gateway);
    if (location == null) return null;
    final description = await localHttp(location, timeout: timeout);
    if (description == null) return null;
    final identity = routerFromDescription(description);
    final service = findWanIpService(description, location);
    if (service == null) return identity;
    final body =
        '<?xml version="1.0"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body><u:GetExternalIPAddress xmlns:u="${service.type}"/>'
        '</s:Body></s:Envelope>';
    final response = await localHttp(
      service.controlUrl,
      timeout: timeout,
      body: body,
      headers: {
        'Content-Type': 'text/xml; charset="utf-8"',
        'SOAPAction': '"${service.type}#GetExternalIPAddress"',
      },
    );
    return RouterInfo(
      wanIp: response == null ? null : parseSoapExternalAddress(response),
      vendor: identity?.vendor,
      model: identity?.model,
    );
  }

  Future<Uri?> _ssdpLocation(String gateway) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final completer = Completer<Uri?>();
    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final location = parseSsdpLocation(
        utf8.decode(datagram.data, allowMalformed: true),
        gateway: gateway,
      );
      if (location != null && !completer.isCompleted) {
        completer.complete(location);
      }
    });
    try {
      final group = InternetAddress('239.255.255.250');
      for (final target in const [
        'urn:schemas-upnp-org:device:InternetGatewayDevice:1',
        'urn:schemas-upnp-org:service:WANIPConnection:1',
        'urn:schemas-upnp-org:service:WANPPPConnection:1',
      ]) {
        final search =
            'M-SEARCH * HTTP/1.1\r\n'
            'HOST: 239.255.255.250:1900\r\n'
            'MAN: "ssdp:discover"\r\n'
            'MX: 1\r\n'
            'ST: $target\r\n\r\n';
        socket.send(utf8.encode(search), group, 1900);
      }
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      await subscription.cancel();
      socket.close();
    }
  }
}

class WanIpService {
  const WanIpService({required this.type, required this.controlUrl});

  final String type;
  final Uri controlUrl;
}

/// Reads the external address from a NAT-PMP reply (version 0, opcode 128).
String? parseNatPmpExternalAddress(Uint8List data) {
  if (data.length < 12 || data[0] != 0 || data[1] != 128) return null;
  final result = (data[2] << 8) | data[3];
  if (result != 0) return null;
  final ip = data.sublist(8, 12).join('.');
  return _usableWan(ip);
}

/// Accepts an SSDP reply only when its description lives on the gateway
/// itself, so a stray device on the network can't pose as the router.
Uri? parseSsdpLocation(String reply, {required String gateway}) {
  for (final line in const LineSplitter().convert(reply)) {
    final split = line.indexOf(':');
    if (split <= 0) continue;
    if (line.substring(0, split).trim().toLowerCase() != 'location') continue;
    final uri = Uri.tryParse(line.substring(split + 1).trim());
    if (uri == null || uri.scheme != 'http' || uri.host != gateway) {
      return null;
    }
    return uri;
  }
  return null;
}

WanIpService? findWanIpService(String xml, Uri base) {
  final services = RegExp(
    r'<service>(.*?)</service>',
    dotAll: true,
    caseSensitive: false,
  );
  for (final match in services.allMatches(xml)) {
    final block = match.group(1)!;
    final type = _tag(block, 'serviceType');
    if (type == null || !RegExp(r'WAN(IP|PPP)Connection:\d').hasMatch(type)) {
      continue;
    }
    final control = _tag(block, 'controlURL');
    if (control == null) continue;
    final url = base.resolve(control);
    if (url.scheme != 'http' || url.host != base.host) return null;
    return WanIpService(type: type, controlUrl: url);
  }
  return null;
}

/// Reads the maker and model from a UPnP device description.
RouterInfo? routerFromDescription(String xml) {
  final vendor = _cleanVendor(_tag(xml, 'manufacturer'));
  var model = _tag(xml, 'modelName');
  final number = _tag(xml, 'modelNumber');
  if (model != null && number != null && !model.contains(number)) {
    model = '$model $number';
  }
  model ??= _tag(xml, 'friendlyName');
  if (vendor == null && model == null) return null;
  return RouterInfo(vendor: vendor, model: model?.trim());
}

/// Guesses the router from its admin page: the login realm or page title
/// usually names it, like "TP-LINK Wireless N Router WR840N".
RouterInfo? routerFromAdminPage(String response) {
  final realm = RegExp(
    r'WWW-Authenticate:\s*Basic\s+realm="([^"]+)"',
    caseSensitive: false,
  ).firstMatch(response)?.group(1);
  final title = RegExp(
    r'<title>\s*([^<]{2,80}?)\s*</title>',
    caseSensitive: false,
  ).firstMatch(response)?.group(1);
  final server = RegExp(
    r'^Server:\s*(.+)$',
    caseSensitive: false,
    multiLine: true,
  ).firstMatch(response)?.group(1);
  for (final text in [realm, title, server]) {
    if (text == null) continue;
    final vendor = _knownVendor(text);
    if (vendor == null) continue;
    final model =
        RegExp(
              r'\b(Archer\s?[A-Z]{1,2}\d+[A-Za-z]*|Deco\s?[A-Z]?\d+|'
              r'TL-[A-Z]+\d+[A-Z]*|[A-Z]{1,3}-?\d{2,4}[A-Z]{0,3})\b',
            )
            .allMatches(text)
            .map((match) => match.group(1)!)
            .where(
              (value) => !RegExp(r'^(?:HTTP|AC|AX|N)-?\d+$').hasMatch(value),
            );
    return RouterInfo(
      vendor: vendor,
      model: model.isEmpty ? null : model.first,
    );
  }
  return null;
}

const _vendors = {
  'tp-link': 'TP-Link',
  'tplink': 'TP-Link',
  'tenda': 'Tenda',
  'mikrotik': 'MikroTik',
  'routeros': 'MikroTik',
  'huawei': 'Huawei',
  'zte': 'ZTE',
  'netis': 'Netis',
  'mercusys': 'Mercusys',
  'd-link': 'D-Link',
  'xiaomi': 'Xiaomi',
  'asus': 'ASUS',
  'netgear': 'Netgear',
  'linksys': 'Linksys',
  'totolink': 'TOTOLINK',
  'cudy': 'Cudy',
  'bdcom': 'BDCOM',
  'v-sol': 'V-SOL',
};

String? _knownVendor(String text) {
  final lower = text.toLowerCase();
  for (final entry in _vendors.entries) {
    if (lower.contains(entry.key)) return entry.value;
  }
  if (lower.contains('archer') || RegExp(r'\bdeco\b').hasMatch(lower)) {
    return 'TP-Link';
  }
  return null;
}

String? _cleanVendor(String? value) {
  if (value == null) return null;
  return _knownVendor(value) ??
      value.replaceAll(RegExp(r',?\s*(Inc|Ltd|Co|Corp)\.?.*$'), '').trim();
}

String? parseSoapExternalAddress(String xml) {
  final ip = _tag(xml, 'NewExternalIPAddress');
  return ip == null ? null : _usableWan(ip);
}

String? _tag(String xml, String name) {
  final match = RegExp(
    '<(?:[\\w-]+:)?$name>\\s*([^<]*?)\\s*</(?:[\\w-]+:)?$name>',
    caseSensitive: false,
  ).firstMatch(xml);
  final value = match?.group(1)?.trim();
  return value == null || value.isEmpty ? null : value;
}

String? _usableWan(String ip) {
  final parts = ip.split('.');
  if (parts.length != 4 || parts.any((part) => int.tryParse(part) == null)) {
    return null;
  }
  if (ip == '0.0.0.0') return null;
  return ip;
}

/// A tiny HTTP/1.1 client for the router only. It talks to private
/// addresses on the local network and nothing else.
Future<String?> localHttp(
  Uri url, {
  required Duration timeout,
  String? body,
  Map<String, String> headers = const {},
  bool includeHeaders = false,
  bool anyStatus = false,
}) async {
  if (url.scheme != 'http' || !isPrivateIpv4(url.host)) return null;
  final socket = await Socket.connect(url.host, url.port, timeout: timeout);
  try {
    final payload = body == null ? null : utf8.encode(body);
    final request = StringBuffer()
      ..write('${payload == null ? 'GET' : 'POST'} ')
      ..write('${url.path.isEmpty ? '/' : url.path}')
      ..write(url.hasQuery ? '?${url.query}' : '')
      ..write(' HTTP/1.1\r\nHost: ${url.host}:${url.port}\r\n')
      ..write('Connection: close\r\n');
    headers.forEach((key, value) => request.write('$key: $value\r\n'));
    if (payload != null) {
      request.write('Content-Length: ${payload.length}\r\n');
    }
    request.write('\r\n');
    socket.add(utf8.encode(request.toString()));
    if (payload != null) socket.add(payload);
    await socket.flush();
    final bytes = <int>[];
    await for (final chunk in socket.timeout(timeout)) {
      bytes.addAll(chunk);
      if (bytes.length > 256 * 1024) break;
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    final split = text.indexOf('\r\n\r\n');
    if (!text.startsWith('HTTP/1.') || split < 0) return null;
    final status = int.tryParse(text.split(' ').elementAtOrNull(1) ?? '');
    if (status != 200 && !anyStatus) return null;
    return includeHeaders ? text : text.substring(split + 4);
  } on Object {
    return null;
  } finally {
    socket.destroy();
  }
}
