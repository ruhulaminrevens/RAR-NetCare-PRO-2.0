import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../measurement.dart';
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
    super.key,
  });

  final AppStrings strings;
  final Target target;
  final VoidCallback onChooseEndpoint;
  final bool isBangla;
  final ThemeMode themeMode;
  final ValueChanged<bool> onLanguageChanged;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width >= 700 ? 28 : 16,
        vertical: 20,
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
