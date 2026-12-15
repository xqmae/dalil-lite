import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../library/library_models.dart';
import '../../session/document_session.dart';
import '../../session/pdf_backend.dart';
import '../a11y/announcer.dart';
import '../l10n/generated/app_localizations.dart';
import '../state/app_controller.dart';
import '../widgets/accessible_dialogs.dart';
import 'reader_screen.dart';
import 'settings_screen.dart';

/// Accessible `DocumentLibrary` home screen (`SPEC.md §2`, `T-08`).
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _importFocusNode = FocusNode(debugLabel: 'library_import');
  final Map<String, FocusNode> _itemFocusNodes = <String, FocusNode>{};

  @override
  void initState() {
    super.initState();
    _searchController.text = widget.controller.libraryQuery;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _importFocusNode.dispose();
    for (final node in _itemFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _focusNodeFor(String documentId) {
    return _itemFocusNodes.putIfAbsent(
      documentId,
      () => FocusNode(debugLabel: 'library_doc_$documentId'),
    );
  }

  Future<void> _handleImport() async {
    final l10n = AppLocalizations.of(context)!;
    final result = await widget.controller.importFromPicker();
    if (!mounted || result == null || result.items.isEmpty) return;

    final announcement = _formatImportAnnouncement(l10n, result);
    AppAnnouncer.announceFrom(context, announcement);
  }

  String _formatImportAnnouncement(
    AppLocalizations l10n,
    BatchImportResult result,
  ) {
    if (result.items.length == 1) {
      final item = result.items.single;
      final fileName = p.basename(item.sourcePath);
      switch (item.status) {
        case ImportItemStatus.imported:
          return l10n.libraryImportSingleSuccess(
            item.document?.displayName ?? fileName,
          );
        case ImportItemStatus.duplicate:
          return l10n.libraryAlreadyInLibrary(
            item.document?.displayName ?? fileName,
          );
        case ImportItemStatus.failed:
          return switch (item.failureReason) {
            ImportFailureReason.tooLarge =>
              l10n.libraryImportFailedFileTooLarge(fileName),
            ImportFailureReason.invalidPdf =>
              l10n.libraryImportFailedInvalidPdf(fileName),
            _ => l10n.libraryImportFailedGeneric(fileName),
          };
      }
    }

    final baseSummary = l10n.libraryImportBatchSummary(
      result.importedCount,
      result.duplicateCount,
      result.failedCount,
    );
    final duplicateItems = result.items.where(
      (i) => i.status == ImportItemStatus.duplicate,
    );
    if (duplicateItems.length == 1) {
      final dup = duplicateItems.single;
      final dupMsg = l10n.libraryAlreadyInLibrary(
        dup.document?.displayName ?? p.basename(dup.sourcePath),
      );
      return '$baseSummary $dupMsg';
    }
    return baseSummary;
  }

  Future<void> _openDocument(LibraryDocument doc) async {
    final l10n = AppLocalizations.of(context)!;
    final openerNode = _focusNodeFor(doc.id);
    final fallbackDirection = Directionality.of(context);

    String? password;
    var rememberPassword = false;
    String? passwordError;

    while (mounted) {
      try {
        final DocumentSession session = await widget.controller.library
            .openDocument(
              doc.id,
              password: password,
              rememberPassword: rememberPassword,
              fallbackDirection: fallbackDirection,
            );
        if (!mounted) {
          await session.close();
          return;
        }
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) =>
                ReaderScreen(controller: widget.controller, session: session),
          ),
        );
        if (mounted) {
          await widget.controller.refreshDocuments();
          restoreFocusAfterDialog(openerNode);
        }
        return;
      } on MissingDocumentFileException {
        if (!mounted) return;
        final action = await showDialog<MissingDocumentAction>(
          context: context,
          builder: (_) => MissingDocumentDialog(documentTitle: doc.displayName),
        );
        if (!mounted) return;
        if (action == MissingDocumentAction.removeFromLibrary) {
          await widget.controller.deleteDocument(doc.id);
          if (!mounted) return;
          AppAnnouncer.announceFrom(
            context,
            l10n.libraryDeletedAnnouncement(doc.displayName),
          );
          restoreFocusAfterDialog(_importFocusNode);
        } else {
          restoreFocusAfterDialog(openerNode);
        }
        return;
      } on PdfOpenException catch (e) {
        if (!mounted) return;
        if (e.reason == PdfOpenFailureReason.passwordRequired ||
            e.reason == PdfOpenFailureReason.wrongPassword) {
          if (e.reason == PdfOpenFailureReason.wrongPassword) {
            passwordError = l10n.passwordWrongError;
            AppAnnouncer.announceFrom(context, passwordError);
          } else {
            passwordError = null;
          }

          final promptResult = await showDialog<PasswordPromptResult>(
            context: context,
            builder: (_) => PasswordPromptDialog(
              documentTitle: doc.displayName,
              initialRemember: rememberPassword,
              errorMessage: passwordError,
            ),
          );
          if (!mounted) return;
          if (promptResult == null) {
            restoreFocusAfterDialog(openerNode);
            return;
          }
          password = promptResult.password;
          rememberPassword = promptResult.rememberPassword;
          continue;
        }

        AppAnnouncer.announceFrom(
          context,
          l10n.libraryImportFailedInvalidPdf(doc.fileName),
        );
        return;
      }
    }
  }

  Future<void> _renameDocument(LibraryDocument doc) async {
    final l10n = AppLocalizations.of(context)!;
    final openerNode = _focusNodeFor(doc.id);
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => AccessibleTextInputDialog(
        title: l10n.libraryRenameDialogTitle,
        fieldLabel: l10n.libraryRenameFieldLabel,
        submitLabel: l10n.commonSave,
        cancelLabel: l10n.commonCancel,
        initialValue: doc.displayName,
        blankErrorMessage: l10n.libraryRenameBlankError,
      ),
    );
    if (!mounted) return;
    if (newName == null) {
      restoreFocusAfterDialog(openerNode);
      return;
    }
    final renamed = await widget.controller.renameDocument(doc.id, newName);
    if (!mounted) return;
    AppAnnouncer.announceFrom(
      context,
      l10n.libraryRenamedAnnouncement(renamed.displayName),
    );
    restoreFocusAfterDialog(openerNode);
  }

  Future<void> _deleteDocument(LibraryDocument doc) async {
    final l10n = AppLocalizations.of(context)!;
    final openerNode = _focusNodeFor(doc.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AccessibleConfirmDialog(
        title: l10n.libraryDeleteDialogTitle,
        body: l10n.libraryDeleteDialogBody(doc.displayName),
        confirmLabel: l10n.commonDelete,
        cancelLabel: l10n.commonCancel,
        isDestructive: true,
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      restoreFocusAfterDialog(openerNode);
      return;
    }
    await widget.controller.deleteDocument(doc.id);
    if (!mounted) return;
    AppAnnouncer.announceFrom(
      context,
      l10n.libraryDeletedAnnouncement(doc.displayName),
    );
    restoreFocusAfterDialog(_importFocusNode);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final hasDocs = widget.controller.hasAnyDocuments;
        final docs = widget.controller.visibleDocuments;
        final dateFormatter = DateFormat.yMMMd(l10n.localeName);

        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.libraryTitle),
            actions: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: FilledButton.icon(
                  key: const Key('library_import_button'),
                  focusNode: _importFocusNode,
                  onPressed: widget.controller.isImporting
                      ? null
                      : _handleImport,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.libraryImportButton),
                ),
              ),
              IconButton(
                key: const Key('library_settings_button'),
                tooltip: l10n.settingsTitle,
                icon: const Icon(Icons.settings),
                onPressed: _openSettings,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (widget.controller.isImporting)
                  const LinearProgressIndicator(),
                // Hidden when library is empty per SPEC.md §2.
                if (hasDocs)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: TextField(
                      key: const Key('library_search_field'),
                      controller: _searchController,
                      onChanged: (value) =>
                          widget.controller.setLibraryQuery(value),
                      decoration: InputDecoration(
                        labelText: l10n.librarySearchLabel,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                key: const Key('library_search_clear'),
                                tooltip: l10n.commonClear,
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  widget.controller.setLibraryQuery('');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                Expanded(
                  child: !hasDocs
                      ? _buildEmptyState(l10n, theme)
                      : docs.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              l10n.librarySearchNoMatches,
                              key: const Key('library_search_no_matches'),
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        )
                      : ListView.separated(
                          key: const Key('library_document_list'),
                          padding: const EdgeInsets.all(16),
                          itemCount: docs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final doc = docs[index];
                            return _buildDocumentCard(
                              doc: doc,
                              l10n: l10n,
                              theme: theme,
                              dateFormatter: dateFormatter,
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(AppLocalizations l10n, ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                l10n.libraryEmptyTitle,
                key: const Key('library_empty_title'),
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.libraryEmptyBody,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('library_empty_import_button'),
              onPressed: widget.controller.isImporting ? null : _handleImport,
              icon: const Icon(Icons.upload_file),
              label: Text(l10n.libraryImportButton),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentCard({
    required LibraryDocument doc,
    required AppLocalizations l10n,
    required ThemeData theme,
    required DateFormat dateFormatter,
  }) {
    final pageCountText = doc.pageCount == null
        ? l10n.libraryPageCountUnknown
        : l10n.libraryPageCount(doc.pageCount!);
    final addedText = l10n.libraryAddedOn(
      dateFormatter.format(doc.addedAt.toLocal()),
    );
    final openerNode = _focusNodeFor(doc.id);

    return Card(
      key: Key('library_doc_card_${doc.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                button: true,
                label: '${doc.displayName}, $pageCountText, $addedText',
                child: InkWell(
                  key: Key('library_doc_open_${doc.id}'),
                  focusNode: openerNode,
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openDocument(doc),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            doc.displayName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$pageCountText · $addedText',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              key: Key('library_doc_rename_${doc.id}'),
              tooltip: '${l10n.commonRename} ${doc.displayName}',
              icon: const Icon(Icons.edit),
              onPressed: () => _renameDocument(doc),
            ),
            IconButton(
              key: Key('library_doc_delete_${doc.id}'),
              tooltip: '${l10n.commonDelete} ${doc.displayName}',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _deleteDocument(doc),
            ),
          ],
        ),
      ),
    );
  }
}
