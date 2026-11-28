import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../measurement.dart';

class EndpointDialog extends StatefulWidget {
  const EndpointDialog({
    required this.target,
    required this.strings,
    super.key,
  });
  final Target target;
  final AppStrings strings;

  @override
  State<EndpointDialog> createState() => _EndpointDialogState();
}

class _EndpointDialogState extends State<EndpointDialog> {
  late final _origin = TextEditingController(
    text: widget.target.isPublic ? '' : widget.target.origin?.toString(),
  );
  late final _token = TextEditingController(text: widget.target.token);
  late int _mode = widget.target.isDemo
      ? 2
      : widget.target.isPublic
      ? 0
      : 1;
  late int _size = widget.target.isPublic || widget.target.isDemo
      ? 8
      : widget.target.size;
  String? _error;

  String t(String key) => widget.strings.t(key);

  @override
  void dispose() {
    _origin.dispose();
    _token.dispose();
    super.dispose();
  }

  void _apply() {
    if (_mode == 0 || _mode == 2) {
      Navigator.pop(
        context,
        _mode == 0 ? Target.startup() : const Target.demo(),
      );
      return;
    }
    final url = Target.parseOrigin(_origin.text);
    if (url == null || !Target.validToken(_token.text)) {
      setState(() => _error = t(url == null ? 'validOrigin' : 'validToken'));
      return;
    }
    final target = Target.live(url, _token.text, _size);
    Navigator.pop(context, target.isPublic ? Target.startup() : target);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('testServerSettings')),
    content: SizedBox(
      width: 380,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: _mode,
              items: [
                DropdownMenuItem(
                  value: 0,
                  child: Text(t('publicTest'), overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: 1,
                  child: Text(
                    t('customHttps'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 2,
                  child: Text(t('localDemo'), overflow: TextOverflow.ellipsis),
                ),
              ],
              onChanged: (value) => setState(() {
                _mode = value ?? 0;
                _error = null;
              }),
            ),
            if (_mode == 1) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _origin,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'HTTPS URL'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _token,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: t('accessToken')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _size,
                decoration: InputDecoration(labelText: t('payloadDirection')),
                items: [
                  for (final size in {1, 4, 8, 32, 64, _size})
                    DropdownMenuItem(value: size, child: Text('$size MiB')),
                ],
                onChanged: (value) => _size = value ?? 8,
              ),
            ],
            if (_mode == 2)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(t('demoDescription')),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('cancelAction')),
      ),
      FilledButton(onPressed: _apply, child: Text(t('applyAction'))),
    ],
  );
}
