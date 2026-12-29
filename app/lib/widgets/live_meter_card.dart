import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../services/live_meter.dart';

/// Settings card that turns the live speed meter on or off and shows
/// today's data use.
class LiveMeterCard extends StatefulWidget {
  const LiveMeterCard({
    required this.strings,
    required this.isBangla,
    required this.meter,
    super.key,
  });

  final AppStrings strings;
  final bool isBangla;
  final MeterControl meter;

  @override
  State<LiveMeterCard> createState() => _LiveMeterCardState();
}

class _LiveMeterCardState extends State<LiveMeterCard> {
  LiveUsage? _usage;
  bool _busy = false;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _refresh = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_usage?.enabled == true) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final usage = await widget.meter.status();
    if (mounted) setState(() => _usage = usage);
  }

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    final usage = on
        ? await widget.meter.turnOn(bangla: widget.isBangla)
        : await widget.meter.turnOff();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _usage = usage ?? _usage;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final usage = _usage;
    final enabled = usage?.enabled ?? false;
    final blocked = enabled && usage?.notificationsAllowed == false;
    final tray = widget.meter.place == LiveMeterPlace.tray;
    return NcCard(
      accent: NcAccent.home.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const NcIconBadge(
                icon: Icons.speed_rounded,
                accent: NcAccent.home,
              ),
              const SizedBox(width: NcSpace.md),
              Expanded(
                child: Text(
                  strings.t('liveMeter'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              strings.t(tray ? 'liveMeterTray' : 'liveMeterNotification'),
            ),
            subtitle: Text(
              strings.t(
                tray ? 'liveMeterTrayBody' : 'liveMeterNotificationBody',
              ),
            ),
            value: enabled,
            onChanged: _busy || usage == null ? null : _toggle,
          ),
          if (tray && enabled)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('trayStartup')),
              subtitle: Text(strings.t('trayStartupBody')),
              value: widget.meter.startWithSystem,
              onChanged: (on) async {
                await widget.meter.setStartWithSystem(on);
                if (mounted) setState(() {});
              },
            ),
          if (tray && enabled)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('taskbarSpeed')),
              subtitle: Text(strings.t('taskbarSpeedBody')),
              value: widget.meter.taskbarSpeed,
              onChanged: (on) async {
                await widget.meter.setTaskbarSpeed(on);
                if (mounted) setState(() {});
              },
            ),
          if (tray && enabled)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('trayKeepRunning')),
              subtitle: Text(strings.t('trayKeepRunningBody')),
              value: widget.meter.closeToTray,
              onChanged: (on) async {
                await widget.meter.setCloseToTray(on);
                if (mounted) setState(() {});
              },
            ),
          if (blocked) ...[
            Text(
              strings.t('liveMeterBlocked'),
              style: TextStyle(color: NcTone.fair.color),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.meter.openNotificationSettings,
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text(strings.t('liveMeterAllow')),
              ),
            ),
          ],
          if (!tray && enabled)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('liveMeterRestart')),
              subtitle: Text(strings.t('liveMeterRestartBody')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: widget.meter.openBackgroundSettings,
            ),
          if (usage != null) ...[
            const SizedBox(height: NcSpace.sm),
            NcGrid(
              minWidth: 110,
              maxColumns: 3,
              children: [
                NcStat(
                  label: strings.t('liveToday'),
                  value: liveBytes(usage.total),
                  icon: Icons.data_usage_rounded,
                  tone: NcTone.good,
                ),
                NcStat(
                  label: strings.t('liveDown'),
                  value: liveBytes(usage.down),
                  icon: Icons.south_rounded,
                ),
                NcStat(
                  label: strings.t('liveUp'),
                  value: liveBytes(usage.up),
                  icon: Icons.north_rounded,
                ),
              ],
            ),
            const SizedBox(height: NcSpace.sm),
            Text(
              strings.t(tray ? 'liveMeterTrayNote' : 'liveMeterNote'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
