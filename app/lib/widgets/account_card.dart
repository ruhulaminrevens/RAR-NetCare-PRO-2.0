import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../services/account_service.dart';
import '../services/storage_service.dart';
import 'account_dialog.dart';

/// Settings card for the Google account: sign in, back up speed tests,
/// sign out and delete the account.
class AccountCard extends StatelessWidget {
  const AccountCard({
    required this.strings,
    required this.account,
    required this.storage,
    super.key,
  });

  final AppStrings strings;
  final AccountService account;
  final StorageService storage;

  Future<void> _open(BuildContext context, {bool register = false}) =>
      showAccountDialog(
        context: context,
        strings: strings,
        account: account,
        storage: storage,
        register: register,
      );

  Future<void> _backUp() async {
    final merged = await account.backUp(await storage.loadHistory());
    if (merged != null) await storage.saveHistory(merged);
  }

  Future<void> _delete(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.t('accountDeleteTitle')),
        content: Text(strings.t('accountDeleteBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.t('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: NcTone.poor.color),
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.t('accountDelete')),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final deleted = await account.deleteAccount();
    if (deleted && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.t('accountDeleted'))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      final theme = Theme.of(context);
      final user = account.user;
      final busy = account.state == AccountState.working;
      final error = account.error;
      return NcCard(
        accent: NcAccent.isp.color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (user == null)
                  const NcIconBadge(
                    icon: Icons.account_circle_rounded,
                    accent: NcAccent.isp,
                  )
                else
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: NcAccent.isp.color,
                    child: Text(
                      (user.name ?? user.email).characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                const SizedBox(width: NcSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? strings.t('account'),
                        style: theme.textTheme.titleMedium,
                      ),
                      if (user != null)
                        Text(user.email, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (busy)
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: NcSpace.md),
            if (user == null) ...[
              Text(strings.t('accountBody')),
              const SizedBox(height: NcSpace.md),
              NcActions(
                children: [
                  FilledButton.icon(
                    key: const ValueKey('accountLogInButton'),
                    onPressed: busy ? null : () => _open(context),
                    icon: const Icon(Icons.login_rounded),
                    label: Text(strings.t('accountLogIn')),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('accountRegisterButton'),
                    onPressed: busy
                        ? null
                        : () => _open(context, register: true),
                    icon: const Icon(Icons.person_add_alt_rounded),
                    label: Text(strings.t('accountRegister')),
                  ),
                ],
              ),
            ] else ...[
              Text(
                account.lastBackup == null
                    ? strings.t('accountNoBackup')
                    : '${strings.t('accountLastBackup')} · '
                          '${MaterialLocalizations.of(context).formatMediumDate(account.lastBackup!)} '
                          '${TimeOfDay.fromDateTime(account.lastBackup!).format(context)}',
              ),
              const SizedBox(height: NcSpace.md),
              NcActions(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: busy ? null : _backUp,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(strings.t('accountBackUp')),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : account.signOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(strings.t('accountSignOut')),
                  ),
                ],
              ),
              const SizedBox(height: NcSpace.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: NcTone.poor.color,
                  ),
                  onPressed: busy ? null : () => _delete(context),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: Text(strings.t('accountDelete')),
                ),
              ),
            ],
            if (error != null && user != null) ...[
              const SizedBox(height: NcSpace.sm),
              Text(
                strings.t(error),
                style: TextStyle(color: NcTone.poor.color),
              ),
            ],
          ],
        ),
      );
    },
  );
}
