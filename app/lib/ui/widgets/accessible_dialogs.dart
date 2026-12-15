import 'package:material_ui/material_ui.dart';

import '../a11y/announcer.dart';
import '../l10n/generated/app_localizations.dart';

/// Restores keyboard / screen-reader focus to [node] on the next frame after a
/// dialog closes (validated in Human Gate 1 / ADR 0002).
void restoreFocusAfterDialog(FocusNode? node) {
  if (node == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (node.canRequestFocus) {
      node.requestFocus();
    }
  });
}

/// Reusable autofocused text-input dialog owning its [TextEditingController]
/// in State so disposal never races the dialog exit animation (ADR 0002).
class AccessibleTextInputDialog extends StatefulWidget {
  const AccessibleTextInputDialog({
    super.key,
    required this.title,
    required this.fieldLabel,
    required this.submitLabel,
    required this.cancelLabel,
    this.initialValue = '',
    this.blankErrorMessage,
    this.allowBlank = false,
  });

  final String title;
  final String fieldLabel;
  final String submitLabel;
  final String cancelLabel;
  final String initialValue;
  final String? blankErrorMessage;
  final bool allowBlank;

  @override
  State<AccessibleTextInputDialog> createState() =>
      _AccessibleTextInputDialogState();
}

class _AccessibleTextInputDialogState extends State<AccessibleTextInputDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (!widget.allowBlank && trimmed.isEmpty) {
      final msg = widget.blankErrorMessage ?? '';
      setState(() => _errorText = msg);
      if (msg.isNotEmpty) {
        AppAnnouncer.announceFrom(context, msg);
      }
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('accessible_text_input_field'),
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: widget.fieldLabel,
          errorText: _errorText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.submitLabel)),
      ],
    );
  }
}

/// Confirmation dialog for destructive or privacy-sensitive actions.
class AccessibleConfirmDialog extends StatelessWidget {
  const AccessibleConfirmDialog({
    super.key,
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.cancelLabel,
    this.isDestructive = false,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(body)),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: isDestructive
              ? FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                )
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}

/// Result returned when the user submits [PasswordPromptDialog].
class PasswordPromptResult {
  const PasswordPromptResult({
    required this.password,
    required this.rememberPassword,
  });

  final String password;
  final bool rememberPassword;
}

/// Accessible password dialog with `"Remember password"` privacy disclosure.
class PasswordPromptDialog extends StatefulWidget {
  const PasswordPromptDialog({
    super.key,
    required this.documentTitle,
    this.initialRemember = false,
    this.errorMessage,
  });

  final String documentTitle;
  final bool initialRemember;
  final String? errorMessage;

  @override
  State<PasswordPromptDialog> createState() => _PasswordPromptDialogState();
}

class _PasswordPromptDialogState extends State<PasswordPromptDialog> {
  final TextEditingController _controller = TextEditingController();
  late bool _rememberPassword;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _rememberPassword = widget.initialRemember;
    _localError = widget.errorMessage;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final pw = _controller.text;
    if (pw.isEmpty) {
      setState(() => _localError = l10n.passwordBlankError);
      AppAnnouncer.announceFrom(context, l10n.passwordBlankError);
      return;
    }
    Navigator.of(context).pop(
      PasswordPromptResult(password: pw, rememberPassword: _rememberPassword),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.passwordDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(l10n.passwordDialogBody(widget.documentTitle)),
            const SizedBox(height: 12),
            TextField(
              key: const Key('pdf_password_field'),
              controller: _controller,
              autofocus: true,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.passwordFieldLabel,
                errorText: _localError,
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const Key('remember_password_checkbox'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _rememberPassword,
              title: Text(l10n.passwordRememberCheckbox),
              subtitle: Text(l10n.passwordRememberDisclosure),
              onChanged: (value) {
                setState(() => _rememberPassword = value ?? false);
              },
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const Key('pdf_password_submit'),
          onPressed: _submit,
          child: Text(l10n.passwordOpenButton),
        ),
      ],
    );
  }
}

/// Choices returned from [MissingDocumentDialog].
enum MissingDocumentAction { removeFromLibrary, backToLibrary }

/// Shown when `pdfs/<id>.pdf` is missing on disk at open time (`SPEC.md §3`).
class MissingDocumentDialog extends StatelessWidget {
  const MissingDocumentDialog({super.key, required this.documentTitle});

  final String documentTitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l10n.missingDocumentTitle),
      content: Text(l10n.missingDocumentBody(documentTitle)),
      actions: <Widget>[
        OutlinedButton(
          onPressed: () =>
              Navigator.of(context).pop(MissingDocumentAction.backToLibrary),
          child: Text(l10n.missingDocumentBackButton),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () =>
              Navigator.of(context)
                  .pop(MissingDocumentAction.removeFromLibrary),
          child: Text(l10n.missingDocumentRemoveButton),
        ),
      ],
    );
  }
}

/// Dedicated `StatefulWidget` dialog for "Go to page" returning a 0-based page
/// index (or `null` if cancelled).
class GoToPageDialog extends StatefulWidget {
  const GoToPageDialog({
    super.key,
    required this.currentPageIndex,
    required this.pageCount,
  });

  final int currentPageIndex;
  final int pageCount;

  @override
  State<GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<GoToPageDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.currentPageIndex + 1}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed > widget.pageCount) {
      final message = l10n.goToPageInvalidError(widget.pageCount);
      setState(() => _errorText = message);
      AppAnnouncer.announceFrom(context, message);
      return;
    }
    Navigator.of(context).pop(parsed - 1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.goToPageDialogTitle),
      content: TextField(
        key: const Key('go_to_page_field'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: l10n.goToPageFieldLabel(widget.pageCount),
          errorText: _errorText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const Key('go_to_page_submit'),
          onPressed: _submit,
          child: Text(l10n.goToPageSubmitButton),
        ),
      ],
    );
  }
}
