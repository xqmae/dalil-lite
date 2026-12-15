import 'package:material_ui/material_ui.dart';

import '../../session/document_session.dart';
import '../../text/document_text.dart';
import '../a11y/announcer.dart';
import '../l10n/generated/app_localizations.dart';

/// Result selected by the user in [DocumentSearchScreen].
class DocumentSearchSelection {
  const DocumentSearchSelection({required this.hit, required this.query});

  final DocumentSearchHit hit;
  final String query;
}

/// Uncapped, cancellable whole-document search screen (`SPEC.md §4`, `T-10`).
///
/// Announces only search start and final summary (including how many un-OCR'd
/// scanned pages were skipped), never spamming per-page progress.
class DocumentSearchScreen extends StatefulWidget {
  const DocumentSearchScreen({
    super.key,
    required this.session,
    this.initialQuery = '',
  });

  final DocumentSession session;
  final String initialQuery;

  @override
  State<DocumentSearchScreen> createState() => _DocumentSearchScreenState();
}

class _DocumentSearchScreenState extends State<DocumentSearchScreen> {
  late final TextEditingController _queryController;
  SearchCancellationToken? _cancellationToken;
  bool _isSearching = false;
  DocumentSearchResult? _result;
  String _lastExecutedQuery = '';

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery);
  }

  @override
  void dispose() {
    _cancellationToken?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final l10n = AppLocalizations.of(context)!;
    final query = _queryController.text.trim();
    if (query.isEmpty) return;

    _cancellationToken?.cancel();
    final token = SearchCancellationToken();
    setState(() {
      _cancellationToken = token;
      _isSearching = true;
      _lastExecutedQuery = query;
    });
    AppAnnouncer.announceFrom(context, l10n.searchDocumentStartedAnnouncement);

    final fallbackDir = Directionality.of(context);
    final result = await widget.session.searchDocument(
      query,
      cancelToken: token,
      fallbackDirection: fallbackDir,
    );

    if (!mounted || token != _cancellationToken) return;
    setState(() {
      _isSearching = false;
      _result = result;
    });

    if (result.cancelled) {
      AppAnnouncer.announceFrom(
        context,
        l10n.searchDocumentCancelledAnnouncement,
      );
      return;
    }

    final summary = result.skippedScannedPages > 0
        ? l10n.searchDocumentSummaryWithSkipped(
            result.hits.length,
            result.skippedScannedPages,
          )
        : l10n.searchDocumentSummary(result.hits.length);
    AppAnnouncer.announceFrom(context, summary);
  }

  void _cancelSearch() {
    _cancellationToken?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final result = _result;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.searchDocumentTitle)),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('doc_search_field'),
                      controller: _queryController,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _runSearch(),
                      decoration: InputDecoration(
                        labelText: l10n.searchDocumentFieldLabel,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_isSearching)
                    OutlinedButton(
                      key: const Key('doc_search_cancel_button'),
                      onPressed: _cancelSearch,
                      child: Text(l10n.searchDocumentCancelButton),
                    )
                  else
                    FilledButton(
                      key: const Key('doc_search_submit_button'),
                      onPressed: _runSearch,
                      child: Text(l10n.searchDocumentStartButton),
                    ),
                ],
              ),
            ),
            if (_isSearching) const LinearProgressIndicator(),
            if (result != null && !_isSearching)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    result.cancelled
                        ? l10n.searchDocumentCancelledAnnouncement
                        : (result.skippedScannedPages > 0
                              ? l10n.searchDocumentSummaryWithSkipped(
                                  result.hits.length,
                                  result.skippedScannedPages,
                                )
                              : l10n.searchDocumentSummary(result.hits.length)),
                    key: const Key('doc_search_summary_text'),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: result == null || result.hits.isEmpty
                  ? const SizedBox.shrink()
                  : ListView.separated(
                      key: const Key('doc_search_results_list'),
                      itemCount: result.hits.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final hit = result.hits[index];
                        final pageNum = hit.pageIndex + 1;
                        final paraNum = hit.paragraphIndex + 1;
                        final hitDirection =
                            DocumentText.detectStrongDirection(
                              hit.paragraphText,
                            ) ??
                            Directionality.of(context);
                        return Semantics(
                          button: true,
                          label: l10n.searchDocumentResultItem(
                            pageNum,
                            paraNum,
                            hit.paragraphText,
                          ),
                          child: InkWell(
                            key: Key('doc_search_hit_$index'),
                            onTap: () => Navigator.of(context).pop(
                              DocumentSearchSelection(
                                hit: hit,
                                query: _lastExecutedQuery,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: ExcludeSemantics(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Text(
                                      l10n.bookmarksDefaultLabel(pageNum),
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Directionality(
                                      textDirection: hitDirection,
                                      child: Text(
                                        hit.paragraphText,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
