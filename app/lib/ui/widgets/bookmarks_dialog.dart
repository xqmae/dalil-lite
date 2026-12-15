import 'package:material_ui/material_ui.dart';

import '../../library/library_models.dart';
import '../../session/document_session.dart';
import '../a11y/announcer.dart';
import '../l10n/generated/app_localizations.dart';
import 'accessible_dialogs.dart';

/// Accessible Bookmarks dialog working identically across `persistent` and
/// `ephemeral` sessions via [DocumentSession].
///
/// Returns the 0-based `pageIndex` to jump to when the user selects a bookmark,
/// or `null` when closed without jumping.
class BookmarksDialog extends StatefulWidget {
  const BookmarksDialog({
    super.key,
    required this.session,
    required this.currentPageIndex,
  });

  final DocumentSession session;
  final int currentPageIndex;

  @override
  State<BookmarksDialog> createState() => _BookmarksDialogState();
}

class _BookmarksDialogState extends State<BookmarksDialog> {
  final TextEditingController _newLabelController = TextEditingController();
  List<Bookmark> _bookmarks = const <Bookmark>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBookmarks();
  }

  @override
  void dispose() {
    _newLabelController.dispose();
    super.dispose();
  }

  Future<void> _loadBookmarks() async {
    final items = await widget.session.listBookmarks();
    if (!mounted) return;
    setState(() {
      _bookmarks = items;
      _loading = false;
    });
  }

  Future<void> _addBookmark() async {
    final l10n = AppLocalizations.of(context)!;
    final currentPageNumber = widget.currentPageIndex + 1;
    final entered = _newLabelController.text.trim();
    final label = entered.isEmpty
        ? l10n.bookmarksDefaultLabel(currentPageNumber)
        : entered;

    final created = await widget.session.addBookmark(
      pageIndex: widget.currentPageIndex,
      label: label,
    );
    _newLabelController.clear();
    await _loadBookmarks();
    if (!mounted) return;
    AppAnnouncer.announceFrom(
      context,
      l10n.bookmarksAddedAnnouncement(created.label),
    );
  }

  Future<void> _renameBookmark(Bookmark bookmark) async {
    final l10n = AppLocalizations.of(context)!;
    final nextLabel = await showDialog<String>(
      context: context,
      builder: (_) => AccessibleTextInputDialog(
        title: l10n.bookmarksRenameDialogTitle,
        fieldLabel: l10n.bookmarksRenameFieldLabel,
        submitLabel: l10n.commonSave,
        cancelLabel: l10n.commonCancel,
        initialValue: bookmark.label,
        blankErrorMessage: l10n.bookmarksRenameBlankError,
      ),
    );
    if (nextLabel == null || !mounted) return;

    await widget.session.renameBookmark(bookmark.id, nextLabel);
    await _loadBookmarks();
    if (!mounted) return;
    AppAnnouncer.announceFrom(
      context,
      l10n.bookmarksRenamedAnnouncement(nextLabel),
    );
  }

  Future<void> _deleteBookmark(Bookmark bookmark) async {
    final l10n = AppLocalizations.of(context)!;
    await widget.session.deleteBookmark(bookmark.id);
    await _loadBookmarks();
    if (!mounted) return;
    AppAnnouncer.announceFrom(context, l10n.bookmarksDeletedAnnouncement);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentPageNumber = widget.currentPageIndex + 1;

    return AlertDialog(
      title: Text(l10n.bookmarksTitle),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('bookmark_new_label_field'),
              controller: _newLabelController,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addBookmark(),
              decoration: InputDecoration(
                labelText: l10n.bookmarksLabelField,
                hintText: l10n.bookmarksDefaultLabel(currentPageNumber),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('bookmark_add_button'),
              onPressed: _addBookmark,
              icon: const Icon(Icons.bookmark_add),
              label: Text(l10n.bookmarksAddButton(currentPageNumber)),
            ),
            const Divider(height: 24),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_bookmarks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  l10n.bookmarksEmpty,
                  key: const Key('bookmarks_empty_label'),
                ),
              )
            else
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _bookmarks.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final bookmark = _bookmarks[index];
                      final pageNum = bookmark.pageIndex + 1;
                      return Row(
                        children: <Widget>[
                          Expanded(
                            child: Semantics(
                              button: true,
                              label: l10n.bookmarksJumpTo(
                                bookmark.label,
                                pageNum,
                              ),
                              child: InkWell(
                                key: Key('bookmark_jump_${bookmark.id}'),
                                onTap: () =>
                                    Navigator.of(context)
                                        .pop(bookmark.pageIndex),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                    horizontal: 4,
                                  ),
                                  child: ExcludeSemantics(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          bookmark.label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                        Text(
                                          l10n.bookmarksDefaultLabel(pageNum),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            key: Key('bookmark_rename_${bookmark.id}'),
                            tooltip: l10n.commonRename,
                            icon: const Icon(Icons.edit),
                            onPressed: () => _renameBookmark(bookmark),
                          ),
                          IconButton(
                            key: Key('bookmark_delete_${bookmark.id}'),
                            tooltip: l10n.commonDelete,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _deleteBookmark(bookmark),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}
