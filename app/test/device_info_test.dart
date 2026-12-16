import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netcare_pro/core/app_strings.dart';
import 'package:netcare_pro/services/device_info_service.dart';
import 'package:netcare_pro/widgets/device_info_card.dart';

ProcessResult _out(String stdout) => ProcessResult(0, 0, stdout, '');

class _FakeService extends DeviceInfoService {
  _FakeService(this.info);

  final DeviceInfo info;

  @override
  Future<DeviceInfo> load() async => info;
}

void main() {
  test('Wi-Fi generations and sizes read the way people say them', () {
    expect(wifiGeneration('802.11ax'), 'Wi-Fi 6');
    expect(wifiGeneration('802.11ac'), 'Wi-Fi 5');
    expect(wifiGeneration('802.11 be'), 'Wi-Fi 7');
    expect(
      wifiGeneration('802.11b 802.11g 802.11n 802.11ac 802.11ax'),
      'Wi-Fi 6',
    );
    expect(wifiGeneration(null), isNull);
    expect(formatBytes(8 * 1024 * 1024 * 1024), '8.0 GB');
    expect(formatBytes(512 * 1024 * 1024), '512 MB');
    expect(formatBytes(null), '—');
  });

  test('fromMap keeps what a platform reported and works out usage', () {
    final info = DeviceInfo.fromMap({
      'model': 'Galaxy A54',
      'cores': 8,
      'ramTotalBytes': 8000,
      'ramFreeBytes': 2000,
      'storageTotalBytes': '1000',
      'storageFreeBytes': '900',
      'uptimeSeconds': 3700,
      'charging': true,
      'gpu': '',
    });
    expect(info.model, 'Galaxy A54');
    expect(info.cores, 8);
    expect(info.ramUsedShare, closeTo(.75, .001));
    expect(info.storageUsedShare, closeTo(.1, .001));
    expect(info.uptime, const Duration(seconds: 3700));
    expect(info.charging, isTrue);
    expect(info.gpu, isNull);
  });

  test('Windows details come from PowerShell and netsh', () async {
    final service = DeviceInfoService(
      platform: 'windows',
      run: (exe, args) async {
        if (exe == 'powershell.exe') {
          return _out(
            '{"name":"RUHUL-PC","manufacturer":"HP","model":"HP Laptop 15",'
            '"osName":"Microsoft Windows 11 Home","osVersion":"24H2",'
            '"cpu":"Intel(R) Core(TM) i5-1235U","cores":10,"threads":12,'
            '"l2CacheKb":6656,"l3CacheKb":12288,"ramTotalBytes":17179869184,'
            '"ramFreeBytes":8589934592,"processes":214,"screen":" x "}',
          );
        }
        if (args.contains('interfaces')) {
          return _out(
            '    Name                   : Wi-Fi\r\n'
            '    Description            : Intel(R) Wi-Fi 6 AX201 160MHz\r\n'
            '    Radio type             : 802.11ax\r\n',
          );
        }
        return _out(
          '    Radio types supported    : 802.11b 802.11g 802.11n 802.11ac 802.11ax\r\n',
        );
      },
    );
    final info = await service.load();
    expect(info.name, 'RUHUL-PC');
    expect(info.cpu, contains('i5-1235U'));
    expect(info.threads, 12);
    expect(info.l3CacheKb, 12288);
    expect(info.processes, 214);
    expect(info.ramUsedShare, closeTo(.5, .001));
    expect(info.wifiStandard, '802.11ax');
    expect(info.wifiAdapter, contains('AX201'));
    expect(info.wifiSupported, endsWith('802.11ax'));
    expect(info.screen, isNull);
  });

  test('Linux details come from /proc and /sys', () async {
    const files = {
      '/etc/os-release': 'NAME="Ubuntu"\nPRETTY_NAME="Ubuntu 24.04 LTS"\n',
      '/proc/cpuinfo':
          'processor\t: 0\nmodel name\t: AMD Ryzen 5 5600H\ncpu cores\t: 6\n'
          'cache size\t: 512 KB\nprocessor\t: 1\n',
      '/proc/meminfo': 'MemTotal:  16000000 kB\nMemAvailable: 4000000 kB\n',
      '/proc/uptime': '7260.5 1000.0',
    };
    final service = DeviceInfoService(
      platform: 'linux',
      read: (path) async => files[path],
      run: (exe, args) async => exe == 'df'
          ? _out('Filesystem 1B-blocks Used Available\n/dev/sda 1000 400 600')
          : _out('x86_64\n'),
    );
    final info = await service.load();
    expect(info.osName, 'Ubuntu 24.04 LTS');
    expect(info.cpu, 'AMD Ryzen 5 5600H');
    expect(info.cores, 6);
    expect(info.threads, 2);
    expect(info.architecture, 'x86_64');
    expect(info.ramUsedShare, closeTo(.75, .001));
    expect(info.storageFreeBytes, 600);
    expect(info.uptime, const Duration(seconds: 7261));
  });

  testWidgets('Home card shows the device, its memory and its Wi-Fi', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DeviceInfoCard(
              strings: const AppStrings(false),
              service: _FakeService(
                const DeviceInfo(
                  manufacturer: 'HP',
                  model: 'HP Laptop 15',
                  osName: 'Windows 11 Home',
                  osVersion: '24H2',
                  cpu: 'Intel Core i5-1235U',
                  cores: 10,
                  threads: 12,
                  l2CacheKb: 6656,
                  l3CacheKb: 12288,
                  processes: 214,
                  ramTotalBytes: 16 * 1024 * 1024 * 1024,
                  ramFreeBytes: 4 * 1024 * 1024 * 1024,
                  wifiStandard: '802.11ax',
                  wifiSupported: '802.11n 802.11ac 802.11ax',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Device information'), findsOneWidget);
    expect(find.text('HP Laptop 15'), findsOneWidget);
    expect(find.text('Windows 11 Home · 24H2'), findsOneWidget);
    expect(find.text('10 cores · 12 threads'), findsOneWidget);
    expect(find.text('L2 6.5 MB · L3 12 MB'), findsOneWidget);
    expect(find.text('214'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('Wi-Fi 6 (802.11ax)'), findsOneWidget);
    expect(find.text('Up to Wi-Fi 6'), findsOneWidget);
  });
}
