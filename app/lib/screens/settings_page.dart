import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../measurement.dart';
import '../services/account_service.dart';
import '../services/live_meter.dart';
import '../services/release_update_service.dart';
import '../services/storage_service.dart';
import '../services/update_controller.dart';
import '../widgets/account_card.dart';
import '../widgets/live_meter_card.dart';
import '../widgets/netcare_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    required this.strings,
    required this.target,
    required this.onChooseEndpoint,
    required this.isBangla,
    required this.themeMode,
    required this.onLanguageChanged,
    required this.onThemeModeChanged,
    this.updates,
    this.liveMeter,
    this.account,
    this.storage,
    super.key,
  });

  final AppStrings strings;
  final Target target;
  final VoidCallback onChooseEndpoint;
  final bool isBangla;
  final ThemeMode themeMode;
  final ValueChanged<bool> onLanguageChanged;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final UpdateController? updates;

  /// The live speed meter; its card shows only where the device supports it.
  final MeterControl? liveMeter;

  /// Google sign-in and backup; shown where the device supports it.
  final AccountService? account;
  final StorageService? storage;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        MediaQuery.sizeOf(context).width >= 700 ? 28 : 16,
        20,
        MediaQuery.sizeOf(context).width >= 700 ? 28 : 16,
        120,
      ),
      children: [
        Text(
          strings.t('settings'),
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 18),
        SectionCard(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dns_outlined),
            title: Text(strings.t('testServerSettings')),
            subtitle: Text(
              strings.t(
                target.isDemo
                    ? 'localDemo'
                    : target.isPublic
                    ? 'publicTest'
                    : 'customHttps',
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onChooseEndpoint,
          ),
        ),
        const SizedBox(height: 16),
        if ((account, storage) case (final signIn?, final store?)
            when signIn.supported) ...[
          AccountCard(strings: strings, account: signIn, storage: store),
          const SizedBox(height: 16),
        ],
        if (liveMeter case final meter? when meter.supported) ...[
          LiveMeterCard(strings: strings, isBangla: isBangla, meter: meter),
          const SizedBox(height: 16),
        ],
        if (updates case final updater?) ...[
          _UpdatesCard(strings: strings, updates: updater),
          const SizedBox(height: 16),
        ],
        SectionCard(
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.translate_rounded),
                title: Text(strings.t('language')),
                subtitle: Text(isBangla ? 'বাংলা' : 'English'),
                value: isBangla,
                onChanged: onLanguageChanged,
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.dark_mode_outlined),
                title: Text(strings.t('appearance')),
                trailing: DropdownButton<ThemeMode>(
                  value: themeMode,
                  items: [
                    for (final mode in ThemeMode.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(strings.t('theme.${mode.name}')),
                      ),
                  ],
                  onChanged: (mode) {
                    if (mode != null) onThemeModeChanged(mode);
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(
              strings.t('privacy'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(strings.t('privacyBody')),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.monitor_heart_rounded),
            title: Text(
              strings.t('about'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text('${strings.t('aboutBody')}\n${strings.t('version')}'),
            ),
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _UpdatesCard extends StatelessWidget {
  const _UpdatesCard({required this.strings, required this.updates});

  final AppStrings strings;
  final UpdateController updates;

  void _showError(BuildContext context, String key) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.t(key))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, child) {
      final offered = updates.available;
      final installed = updates.installed;
      final status = switch (updates.status) {
        UpdateStatus.checking => 'checkingUpdates',
        UpdateStatus.current => 'appUpToDate',
        UpdateStatus.available => null,
        UpdateStatus.failed => 'updateCheckFailed',
        UpdateStatus.unsupported => 'updateUnsupported',
        UpdateStatus.idle => null,
      };
      return SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.t('appUpdates'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (installed != null)
              Text('${strings.t('installedVersion')} · v${installed.version}'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('autoUpdateCheck')),
              value: updates.auto,
              onChanged: !updates.canEditPreference
                  ? null
                  : (enabled) async {
                      if (!await updates.setAutomatic(enabled)) {
                        _showError(context, 'updatePreferenceFailed');
                      }
                    },
            ),
            if (status != null) Text(strings.t(status)),
            if (updates.viaPlay && updates.status == UpdateStatus.available)
              Text(strings.t('updatePlayAvailable')),
            if (offered != null) ...[
              const SizedBox(height: 8),
              Text(
                [
                  strings.t('updateAvailable'),
                  'v${offered.version}',
                  if (offered.prerelease) strings.t('updatePrerelease'),
                ].join(' · '),
              ),
              if (offered.signing == SigningCompatibility.different)
                Text(strings.t('updateSigningMismatch')),
              if (offered.signing == SigningCompatibility.unknown)
                Text(strings.t('updateSigningUnknown')),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: updates.status == UpdateStatus.checking
                      ? null
                      : updates.check,
                  icon: const Icon(Icons.refresh),
                  label: Text(strings.t('checkUpdates')),
                ),
                if (updates.playUpdateReady)
                  FilledButton.icon(
                    onPressed: () async {
                      if (!await updates.updateFromPlay()) {
                        _showError(context, 'updatePlayFailed');
                      }
                    },
                    icon: const Icon(Icons.system_update_outlined),
                    label: Text(strings.t('updateFromPlay')),
                  ),
                if (offered != null && offered.canDownloadUpdate)
                  FilledButton(
                    onPressed: () async {
                      if (!await updates.open(offered, download: true)) {
                        _showError(context, 'updateOpenFailed');
                      }
                    },
                    child: Text(strings.t('downloadUpdate')),
                  ),
                if (offered != null)
                  TextButton(
                    onPressed: () async {
                      if (!await updates.open(offered, download: false)) {
                        _showError(context, 'updateOpenFailed');
                      }
                    },
                    child: Text(strings.t('releaseDetails')),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
