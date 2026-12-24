import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_components.dart';
import '../design/nc_tokens.dart';
import '../models/speed_test_result.dart';
import '../services/account_service.dart';
import '../services/storage_service.dart';

/// Opens the login and registration form. Returns true when the person is
/// logged in afterwards.
Future<bool> showAccountDialog({
  required BuildContext context,
  required AppStrings strings,
  required AccountService account,
  required StorageService storage,
  bool register = false,
}) async {
  account.clearError();
  final done = await showDialog<bool>(
    context: context,
    builder: (context) => AccountDialog(
      strings: strings,
      account: account,
      storage: storage,
      register: register,
    ),
  );
  if (done != true || !context.mounted) return false;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        strings.t(register ? 'accountVerifySent' : 'accountWelcome'),
      ),
    ),
  );
  return true;
}

/// Email login and registration, with Google sign-in where it is offered.
class AccountDialog extends StatefulWidget {
  const AccountDialog({
    required this.strings,
    required this.account,
    required this.storage,
    this.register = false,
    super.key,
  });

  final AppStrings strings;
  final AccountService account;
  final StorageService storage;
  final bool register;

  @override
  State<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<AccountDialog> {
  late bool _register = widget.register;
  bool _showPassword = false;
  String? _notice;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  String t(String key) => widget.strings.t(key);

  @override
  void dispose() {
    widget.account.cancelSignIn();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final account = widget.account;
    final local = await widget.storage.loadHistory();
    final merged = _register
        ? await account.register(
            name: _name.text,
            email: _email.text,
            password: _password.text,
            local: local,
          )
        : await account.logIn(
            email: _email.text,
            password: _password.text,
            local: local,
          );
    await _finish(merged);
  }

  Future<void> _google() async {
    final merged = await widget.account.signIn(
      await widget.storage.loadHistory(),
    );
    await _finish(merged);
  }

  Future<void> _finish(List<SpeedTestResult>? merged) async {
    if (merged != null) await widget.storage.saveHistory(merged);
    // A failed backup still leaves the person logged in.
    if (widget.account.user != null && mounted) Navigator.pop(context, true);
  }

  Future<void> _forgot() async {
    final sent = await widget.account.resetPassword(_email.text);
    if (sent && mounted) setState(() => _notice = t('accountResetSent'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.account,
    builder: (context, _) {
      final theme = Theme.of(context);
      final busy = widget.account.state == AccountState.working;
      final error = widget.account.error;
      return AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(
          NcSpace.card,
          NcSpace.card,
          NcSpace.card,
          0,
        ),
        title: NcCardHeader(
          title: t('accountLoginTitle'),
          subtitle: t('accountBody'),
          icon: Icons.account_circle_rounded,
          accent: NcAccent.isp,
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400, minWidth: 300),
          child: SingleChildScrollView(
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(t('accountLogIn')),
                        icon: const Icon(Icons.login_rounded),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(t('accountRegister')),
                        icon: const Icon(Icons.person_add_alt_rounded),
                      ),
                    ],
                    selected: {_register},
                    onSelectionChanged: busy
                        ? null
                        : (value) {
                            widget.account.clearError();
                            setState(() {
                              _register = value.first;
                              _notice = null;
                            });
                          },
                  ),
                  const SizedBox(height: NcSpace.md),
                  if (_register) ...[
                    TextField(
                      key: const ValueKey('accountName'),
                      controller: _name,
                      enabled: !busy,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      decoration: InputDecoration(
                        labelText: t('accountName'),
                        prefixIcon: const Icon(Icons.badge_outlined),
                      ),
                    ),
                    const SizedBox(height: NcSpace.sm),
                  ],
                  TextField(
                    key: const ValueKey('accountEmail'),
                    controller: _email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      labelText: t('accountEmail'),
                      prefixIcon: const Icon(Icons.alternate_email_rounded),
                    ),
                  ),
                  const SizedBox(height: NcSpace.sm),
                  TextField(
                    key: const ValueKey('accountPassword'),
                    controller: _password,
                    enabled: !busy,
                    obscureText: !_showPassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: [
                      _register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    onSubmitted: (_) => busy ? null : _submit(),
                    decoration: InputDecoration(
                      labelText: t('accountPassword'),
                      helperText: _register ? t('accountPasswordHint') : null,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: t(
                          _showPassword
                              ? 'accountHidePassword'
                              : 'accountShowPassword',
                        ),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                        ),
                      ),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: NcSpace.sm),
                    NcNotice(
                      icon: Icons.error_outline_rounded,
                      text: t(error),
                      tone: NcTone.poor,
                    ),
                  ] else if (_notice != null) ...[
                    const SizedBox(height: NcSpace.sm),
                    NcNotice(
                      icon: Icons.mark_email_read_outlined,
                      text: _notice!,
                      tone: NcTone.good,
                    ),
                  ],
                  const SizedBox(height: NcSpace.md),
                  FilledButton.icon(
                    key: const ValueKey('accountSubmit'),
                    onPressed: busy ? null : _submit,
                    icon: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _register
                                ? Icons.person_add_alt_rounded
                                : Icons.login_rounded,
                          ),
                    label: Text(
                      t(_register ? 'accountCreate' : 'accountLogIn'),
                    ),
                  ),
                  if (!_register)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: busy ? null : _forgot,
                        child: Text(t('accountForgot')),
                      ),
                    ),
                  if (widget.account.googleSupported) ...[
                    const SizedBox(height: NcSpace.xs),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: NcSpace.sm,
                          ),
                          child: Text(
                            t('accountOr'),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: NcSpace.sm),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _google,
                      icon: const Icon(Icons.g_mobiledata_rounded),
                      label: Text(t('accountSignIn')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: widget.account.waitingForBrowser
                ? widget.account.cancelSignIn
                : busy
                ? null
                : () => Navigator.pop(context, false),
            child: Text(t('cancel')),
          ),
        ],
      );
    },
  );
}
