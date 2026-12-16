import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/history_summary.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/speed_test_result.dart';
import '../services/account_service.dart';
import '../widgets/netcare_widgets.dart';

/// Every saved speed test: a summary with the download trend, a filter by
/// connection, and one card per test.
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    required this.strings,
    required this.history,
    required this.onClear,
    this.account,
    this.onLogIn,
    super.key,
  });

  final AppStrings strings;
  final List<SpeedTestResult> history;
  final Future<void> Function() onClear;

  /// Shows whether the records are backed up; null hides the line.
  final AccountService? account;
  final VoidCallback? onLogIn;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  /// The connection kind shown, or null for all.
  String? _connection;

  AppStrings get strings => widget.strings;

  Future<void> _export() async {
    await Clipboard.setData(ClipboardData(text: historyCsv(widget.history)));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.t('historyExported'))));
  }

  Future<void> _confirmClear() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.t('historyClearTitle')),
        content: Text(strings.t('historyClearBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.t('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: NcPalette.poor),
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.t('clearHistory')),
          ),
        ],
      ),
    );
    if (yes == true) await widget.onClear();
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final connections = historyConnections(history);
    final connection = connections.contains(_connection) ? _connection : null;
    final shown = connection == null
        ? history
        : history.where((r) => r.connectionType?.trim() == connection).toList();
    return ListView(
      padding: ncPagePadding(context, top: NcSpace.lg),
      children: [
        NcPageHeader(
          title: strings.t('history'),
          subtitle: strings.t('historySubtitle'),
          icon: Icons.history_rounded,
          accent: NcAccent.records,
          trailing: history.isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: strings.t('historyExport'),
                      onPressed: _export,
                      icon: const Icon(Icons.table_view_rounded),
                    ),
                    IconButton(
                      tooltip: strings.t('clearHistory'),
                      onPressed: _confirmClear,
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
        ),
        if (widget.account case final account?) ...[
          const SizedBox(height: NcSpace.md),
          ListenableBuilder(
            listenable: account,
            builder: (context, _) => _BackupLine(
              strings: strings,
              account: account,
              onLogIn: widget.onLogIn,
            ),
          ),
        ],
        if (history.isEmpty) ...[
          const SizedBox(height: NcSpace.lg),
          NcCard(
            child: NcEmptyState(
              icon: Icons.query_stats_rounded,
              title: strings.t('noHistory'),
              message: strings.t('historyEmptyBody'),
            ),
          ),
        ] else ...[
          NcSectionLabel(strings.t('historySummary')),
          _SummaryCard(strings: strings, summary: HistorySummary.of(shown)),
          NcSectionLabel(strings.t('historyTests2')),
          if (connections.length > 1) ...[
            Wrap(
              spacing: NcSpace.sm,
              runSpacing: NcSpace.sm,
              children: [
                ChoiceChip(
                  label: Text(strings.t('historyAll')),
                  selected: connection == null,
                  onSelected: (_) => setState(() => _connection = null),
                ),
                for (final kind in connections)
                  ChoiceChip(
                    label: Text(kind),
                    selected: connection == kind,
                    onSelected: (_) => setState(() => _connection = kind),
                  ),
              ],
            ),
            const SizedBox(height: NcSpace.md),
          ],
          if (shown.isEmpty)
            NcCard(
              child: NcEmptyState(
                icon: Icons.filter_alt_off_rounded,
                message: strings.t('historyFilterEmpty'),
              ),
            ),
          for (final result in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: NcSpace.gap),
              child: _TestCard(strings: strings, result: result),
            ),
        ],
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.strings, required this.summary});

  final AppStrings strings;
  final HistorySummary summary;

  @override
  Widget build(BuildContext context) {
    String reading(double? v) => v == null ? '—' : v.toStringAsFixed(1);
    final trend = summary.downloadTrend;
    return NcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NcGrid(
            minWidth: 130,
            maxColumns: 5,
            children: [
              NcStat(
                label: strings.t('historyTests'),
                value: '${summary.count}',
                icon: Icons.tag_rounded,
              ),
              NcStat(
                label: strings.t('historyAvgDown'),
                value: reading(summary.averageDownload),
                unit: summary.averageDownload == null ? null : 'Mbps',
                tone: NcTone.throughput(summary.averageDownload),
                icon: Icons.download_rounded,
              ),
              NcStat(
                label: strings.t('historyBestDown'),
                value: reading(summary.bestDownload),
                unit: summary.bestDownload == null ? null : 'Mbps',
                icon: Icons.emoji_events_outlined,
              ),
              NcStat(
                label: strings.t('historyAvgUp'),
                value: reading(summary.averageUpload),
                unit: summary.averageUpload == null ? null : 'Mbps',
                tone: NcTone.throughput(summary.averageUpload),
                icon: Icons.upload_rounded,
              ),
              NcStat(
                label: strings.t('historyMedianPing'),
                value: reading(summary.medianPing),
                unit: summary.medianPing == null ? null : 'ms',
                tone: NcTone.latency(summary.medianPing),
                icon: Icons.network_ping_rounded,
              ),
            ],
          ),
          if (trend.whereType<double>().length > 1) ...[
            const SizedBox(height: NcSpace.lg),
            Text(
              strings.t('historyTrend').replaceAll('{n}', '${trend.length}'),
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: context.ncMuted),
            ),
            const SizedBox(height: NcSpace.sm),
            NcSparkline(values: trend, color: NcPalette.teal, height: 56),
          ],
        ],
      ),
    );
  }
}

class _TestCard extends StatelessWidget {
  const _TestCard({required this.strings, required this.result});

  final AppStrings strings;
  final SpeedTestResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String reading(double? value) => value?.toStringAsFixed(1) ?? '—';
    final score = result.healthScore;
    final meta = [
      result.mode == 'local_demo'
          ? strings.t('localDemo')
          : result.connectionType,
      result.isp,
      result.location,
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    return NcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _formatDate(result.timestamp),
                      style: theme.textTheme.titleSmall,
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.ncMuted,
                        ),
                      ),
                  ],
                ),
              ),
              if (score != null)
                NcTag(
                  '$score/100',
                  color: score >= 75
                      ? NcPalette.good
                      : score >= 55
                      ? NcPalette.fair
                      : NcPalette.poor,
                ),
              IconButton(
                tooltip: strings.t('copyReport'),
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: result.toPrettyJson()),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(strings.t('copied'))));
                },
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
          const SizedBox(height: NcSpace.md),
          NcGrid(
            minWidth: 120,
            maxColumns: 4,
            children: [
              NcStat(
                label: strings.t('download'),
                value: reading(result.downloadMbps),
                unit: result.downloadMbps == null ? null : 'Mbps',
                caption: result.downloadMbps == null
                    ? null
                    : megabytesPerSecond(result.downloadMbps),
                tone: NcTone.throughput(result.downloadMbps),
              ),
              NcStat(
                label: strings.t('upload'),
                value: reading(result.uploadMbps),
                unit: result.uploadMbps == null ? null : 'Mbps',
                tone: NcTone.throughput(result.uploadMbps),
              ),
              NcStat(
                label: strings.t('latency'),
                value: reading(result.pingMs),
                unit: result.pingMs == null ? null : 'ms',
                tone: NcTone.latency(result.pingMs),
              ),
              NcStat(
                label: strings.t('jitter'),
                value: reading(result.jitterMs),
                unit: result.jitterMs == null ? null : 'ms',
                tone: NcTone.latency(result.jitterMs, good: 10, fair: 30),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

/// Where the records live: on this device only, or also in the cloud.
class _BackupLine extends StatelessWidget {
  const _BackupLine({
    required this.strings,
    required this.account,
    required this.onLogIn,
  });

  final AppStrings strings;
  final AccountService account;
  final VoidCallback? onLogIn;

  @override
  Widget build(BuildContext context) {
    final user = account.user;
    final last = account.lastBackup;
    final text = user == null
        ? strings.t('recordsLocalOnly')
        : last == null
        ? '${strings.t('accountSignedInAs')} · ${user.email}'
        : '${strings.t('recordsBackedUp')} · '
              '${MaterialLocalizations.of(context).formatMediumDate(last)} '
              '${TimeOfDay.fromDateTime(last).format(context)}';
    return NcNotice(
      icon: user == null
          ? Icons.phone_android_rounded
          : Icons.cloud_done_rounded,
      text: text,
      tone: user == null ? NcTone.neutral : NcTone.good,
      action: user == null && onLogIn != null
          ? TextButton(
              onPressed: onLogIn,
              child: Text(strings.t('recordsLoginToBackUp')),
            )
          : null,
    );
  }
}
