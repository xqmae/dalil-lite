import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../session/document_session.dart';
import '../../text/document_text.dart';
import '../a11y/announcer.dart';
import '../l10n/generated/app_localizations.dart';
import '../state/app_controller.dart';
import '../theme/app_themes.dart';
import '../widgets/accessible_dialogs.dart';
import '../widgets/bookmarks_dialog.dart';
import '../widgets/highlight_text_controller.dart';
import 'document_search_screen.dart';
import 'settings_screen.dart';

enum _ReaderMenuAction { goToPage, copyPageText, settings, forgetPassword }

enum _NavigationOrigin { initial, nextButton, previousButton, jump }

/// Accessible PDF Reader screen (`SPEC.md §3–§6`, `T-09`, `T-10`).
///
/// Layout strictly uses a compact top bar above a lazy `ListView.builder` of
/// paragraphs (zero bottom bar), rendering each paragraph inside explicit
/// `Directionality(textDirection: paragraph.direction)` using Gate 1's
/// read-only multiline `TextField`.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.controller,
    required this.session,
  });

  final AppController controller;
  final DocumentSession session;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final FocusNode _previousFocusNode = FocusNode(debugLabel: 'reader_prev');
  final FocusNode _nextFocusNode = FocusNode(debugLabel: 'reader_next');
  final FocusNode _pageIndicatorFocusNode = FocusNode(
    debugLabel: 'reader_page_indicator',
  );
  final FocusNode _bookmarksFocusNode = FocusNode(
    debugLabel: 'reader_bookmarks',
  );
  final FocusNode _docSearchFocusNode = FocusNode(
    debugLabel: 'reader_doc_search',
  );
  final FocusNode _moreMenuFocusNode = FocusNode(debugLabel: 'reader_menu');
  final FocusNode _findFieldFocusNode = FocusNode(
    debugLabel: 'reader_find_field',
  );
  final FocusNode _contentFocusNode = FocusNode(debugLabel: 'reader_content');
  final FocusNode _targetParagraphFocusNode = FocusNode(
    debugLabel: 'reader_target_paragraph',
  );

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _findController = TextEditingController();

  PageText? _pageText;
  bool _isLoadingPage = true;
  int _loadGeneration = 0;

  // In-page Find state (`T-10`)
  bool _showFindBar = false;
  List<ParagraphMatch> _pageMatches = const <ParagraphMatch>[];
  int _activeMatchIndex = -1;
  int? _focusedParagraphIndex;

  bool _sessionClosed = false;

  DocumentSession get _session => widget.session;
  int get _currentPageIndex => _session.currentPageIndex;
  int get _pageCount => _session.pageCount;

  @override
  void initState() {
    super.initState();
    widget.controller.attachActiveSession(_session);
    _loadCurrentPage(origin: _NavigationOrigin.initial);
  }

  @override
  void dispose() {
    if (widget.controller.activeSession == _session) {
      widget.controller.attachActiveSession(null);
    }
    if (!_sessionClosed && !_session.isClosed) {
      _sessionClosed = true;
      unawaited(_session.close());
    }
    _previousFocusNode.dispose();
    _nextFocusNode.dispose();
    _pageIndicatorFocusNode.dispose();
    _bookmarksFocusNode.dispose();
    _docSearchFocusNode.dispose();
    _moreMenuFocusNode.dispose();
    _findFieldFocusNode.dispose();
    _contentFocusNode.dispose();
    _targetParagraphFocusNode.dispose();
    _scrollController.dispose();
    _findController.dispose();
    super.dispose();
  }

  Future<void> _closeAndPop() async {
    if (!_sessionClosed && !_session.isClosed) {
      _sessionClosed = true;
      await _session.close();
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _loadCurrentPage({
    required _NavigationOrigin origin,
    int? targetParagraphIndex,
    String? highlightQuery,
  }) async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoadingPage = true;
      _focusedParagraphIndex = targetParagraphIndex;
    });

    final pageText = await _session.loadPage(_currentPageIndex);
    if (!mounted || generation != _loadGeneration) return;

    setState(() {
      _pageText = pageText;
      _isLoadingPage = false;
      if (highlightQuery != null) {
        _showFindBar = true;
        _findController.text = highlightQuery;
      }
      _recomputePageMatches(
        pageText: pageText,
        preferParagraphIndex: targetParagraphIndex,
      );
    });

    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }

    _handlePostNavigationFocusAndAnnouncement(
      origin: origin,
      targetParagraphIndex: targetParagraphIndex,
    );
  }

  void _handlePostNavigationFocusAndAnnouncement({
    required _NavigationOrigin origin,
    int? targetParagraphIndex,
  }) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final pageNum = _currentPageIndex + 1;

    switch (origin) {
      case _NavigationOrigin.initial:
        break;
      case _NavigationOrigin.nextButton:
        final isLast = _currentPageIndex >= _pageCount - 1;
        if (isLast) {
          AppAnnouncer.announceFrom(
            context,
            l10n.readerLastPageReached(_pageCount),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_pageCount > 1 && _previousFocusNode.canRequestFocus) {
              _previousFocusNode.requestFocus();
            } else if (_pageIndicatorFocusNode.canRequestFocus) {
              _pageIndicatorFocusNode.requestFocus();
            }
          });
        } else {
          AppAnnouncer.announceFrom(
            context,
            l10n.readerPageChangedAnnouncement(pageNum, _pageCount),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _nextFocusNode.canRequestFocus) {
              _nextFocusNode.requestFocus();
            }
          });
        }
      case _NavigationOrigin.previousButton:
        final isFirst = _currentPageIndex <= 0;
        if (isFirst) {
          AppAnnouncer.announceFrom(
            context,
            l10n.readerFirstPageReached(_pageCount),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_pageCount > 1 && _nextFocusNode.canRequestFocus) {
              _nextFocusNode.requestFocus();
            } else if (_pageIndicatorFocusNode.canRequestFocus) {
              _pageIndicatorFocusNode.requestFocus();
            }
          });
        } else {
          AppAnnouncer.announceFrom(
            context,
            l10n.readerPageChangedAnnouncement(pageNum, _pageCount),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _previousFocusNode.canRequestFocus) {
              _previousFocusNode.requestFocus();
            }
          });
        }
      case _NavigationOrigin.jump:
        AppAnnouncer.announceFrom(
          context,
          l10n.readerPageChangedAnnouncement(pageNum, _pageCount),
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (targetParagraphIndex != null &&
              _targetParagraphFocusNode.canRequestFocus) {
            _targetParagraphFocusNode.requestFocus();
          } else if (_contentFocusNode.canRequestFocus) {
            _contentFocusNode.requestFocus();
          }
        });
    }
  }

  void _navigateToPage(
    int targetPageIndex, {
    required _NavigationOrigin origin,
    int? targetParagraphIndex,
    String? highlightQuery,
  }) {
    if (targetPageIndex < 0 || targetPageIndex >= _pageCount) return;
    _session.goToPage(targetPageIndex);
    _loadCurrentPage(
      origin: origin,
      targetParagraphIndex: targetParagraphIndex,
      highlightQuery: highlightQuery,
    );
  }

  void _recomputePageMatches({
    required PageText? pageText,
    int? preferParagraphIndex,
  }) {
    final query = _findController.text;
    if (pageText == null ||
        !_showFindBar ||
        DocumentText.normalizeForSearch(query).trim().isEmpty) {
      _pageMatches = const <ParagraphMatch>[];
      _activeMatchIndex = -1;
      return;
    }

    final matches = DocumentText.findMatchesInPage(pageText, query);
    _pageMatches = matches;
    if (matches.isEmpty) {
      _activeMatchIndex = -1;
    } else if (preferParagraphIndex != null) {
      final preferred = matches.indexWhere(
        (m) => m.paragraphIndex == preferParagraphIndex,
      );
      _activeMatchIndex = preferred >= 0 ? preferred : 0;
    } else {
      _activeMatchIndex = 0;
    }
  }

  void _onFindQueryChanged(String _) {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _recomputePageMatches(pageText: _pageText);
    });
    final query = _findController.text.trim();
    if (query.isEmpty) return;
    if (_pageMatches.isEmpty) {
      AppAnnouncer.announceFrom(context, l10n.findNoMatches);
    } else {
      AppAnnouncer.announceFrom(
        context,
        l10n.findMatchCounter(_activeMatchIndex + 1, _pageMatches.length),
      );
    }
  }

  void _stepFindMatch(int delta) {
    final l10n = AppLocalizations.of(context)!;
    if (_pageMatches.isEmpty) {
      AppAnnouncer.announceFrom(context, l10n.findNoMatches);
      return;
    }
    final next =
        (_activeMatchIndex + delta + _pageMatches.length) % _pageMatches.length;
    setState(() {
      _activeMatchIndex = next;
      _focusedParagraphIndex = _pageMatches[next].paragraphIndex;
    });
    AppAnnouncer.announceFrom(
      context,
      l10n.findMatchCounter(next + 1, _pageMatches.length),
    );
  }

  void _toggleFindBar() {
    setState(() {
      _showFindBar = !_showFindBar;
      if (!_showFindBar) {
        _findController.clear();
        _pageMatches = const <ParagraphMatch>[];
        _activeMatchIndex = -1;
      } else {
        _recomputePageMatches(pageText: _pageText);
      }
    });
    if (_showFindBar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _findFieldFocusNode.canRequestFocus) {
          _findFieldFocusNode.requestFocus();
        }
      });
    }
  }

  Future<void> _openGoToPageDialog({FocusNode? returnFocus}) async {
    final target = await showDialog<int>(
      context: context,
      builder: (_) => GoToPageDialog(
        currentPageIndex: _currentPageIndex,
        pageCount: _pageCount,
      ),
    );
    if (!mounted) return;
    if (target == null) {
      restoreFocusAfterDialog(returnFocus ?? _pageIndicatorFocusNode);
      return;
    }
    _navigateToPage(target, origin: _NavigationOrigin.jump);
  }

  Future<void> _openBookmarksDialog() async {
    final targetPage = await showDialog<int>(
      context: context,
      builder: (_) => BookmarksDialog(
        session: _session,
        currentPageIndex: _currentPageIndex,
      ),
    );
    if (!mounted) return;
    if (targetPage == null) {
      restoreFocusAfterDialog(_bookmarksFocusNode);
      return;
    }
    _navigateToPage(targetPage, origin: _NavigationOrigin.jump);
  }

  Future<void> _openWholeDocumentSearch() async {
    final selection = await Navigator.of(context).push<DocumentSearchSelection>(
      MaterialPageRoute<DocumentSearchSelection>(
        builder: (_) => DocumentSearchScreen(
          session: _session,
          initialQuery: _findController.text,
        ),
      ),
    );
    if (!mounted) return;
    if (selection == null) {
      restoreFocusAfterDialog(_docSearchFocusNode);
      return;
    }
    _navigateToPage(
      selection.hit.pageIndex,
      origin: _NavigationOrigin.jump,
      targetParagraphIndex: selection.hit.paragraphIndex,
      highlightQuery: selection.query,
    );
  }

  Future<void> _copyPageText() async {
    final pageText = _pageText;
    if (pageText == null || !pageText.hasText) return;
    final l10n = AppLocalizations.of(context)!;
    await Clipboard.setData(ClipboardData(text: pageText.toClipboardText()));
    if (!mounted) return;
    AppAnnouncer.announceFrom(context, l10n.readerCopiedToClipboard);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _forgetSavedPassword() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AccessibleConfirmDialog(
        title: l10n.forgetPasswordDialogTitle,
        body: l10n.forgetPasswordDialogBody(_session.document.displayName),
        confirmLabel: l10n.forgetPasswordConfirmButton,
        cancelLabel: l10n.commonCancel,
        isDestructive: true,
      ),
    );
    if (confirmed != true || !mounted) {
      restoreFocusAfterDialog(_moreMenuFocusNode);
      return;
    }
    await _session.forgetSavedPassword();
    if (!mounted) return;
    setState(() {});
    AppAnnouncer.announceFrom(context, l10n.forgetPasswordAnnouncement);
    restoreFocusAfterDialog(_moreMenuFocusNode);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final settings = widget.controller.settings;
        final pageText = _pageText;
        final canGoPrev = _currentPageIndex > 0;
        final canGoNext = _currentPageIndex < _pageCount - 1;
        final canCopy = pageText != null && pageText.hasText;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              unawaited(_closeAndPop());
            }
          },
          child: Scaffold(
            // Compact top bar ONLY (zero bottom bar per SPEC.md §6).
            appBar: AppBar(
              leading: IconButton(
                key: const Key('reader_back_button'),
                tooltip: l10n.readerBackToLibrary,
                icon: const Icon(Icons.arrow_back),
                onPressed: _closeAndPop,
              ),
              titleSpacing: 0,
              title: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      key: const Key('reader_prev_button'),
                      focusNode: _previousFocusNode,
                      tooltip: l10n.readerPreviousPage,
                      icon: const Icon(Icons.chevron_left),
                      onPressed: canGoPrev
                          ? () => _navigateToPage(
                              _currentPageIndex - 1,
                              origin: _NavigationOrigin.previousButton,
                            )
                          : null,
                    ),
                    Semantics(
                      button: true,
                      label:
                          '${l10n.readerPageIndicator(_currentPageIndex + 1, _pageCount)}. ${l10n.readerGoToPage}',
                      child: TextButton(
                        key: const Key('reader_page_indicator'),
                        focusNode: _pageIndicatorFocusNode,
                        onPressed: () => _openGoToPageDialog(
                          returnFocus: _pageIndicatorFocusNode,
                        ),
                        child: ExcludeSemantics(
                          child: Text(
                            l10n.readerPageIndicator(
                              _currentPageIndex + 1,
                              _pageCount,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('reader_next_button'),
                      focusNode: _nextFocusNode,
                      tooltip: l10n.readerNextPage,
                      icon: const Icon(Icons.chevron_right),
                      onPressed: canGoNext
                          ? () => _navigateToPage(
                              _currentPageIndex + 1,
                              origin: _NavigationOrigin.nextButton,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                IconButton(
                  key: const Key('reader_find_button'),
                  tooltip: l10n.findOnPageButton,
                  icon: const Icon(Icons.find_in_page),
                  onPressed: _toggleFindBar,
                ),
                IconButton(
                  key: const Key('reader_doc_search_button'),
                  focusNode: _docSearchFocusNode,
                  tooltip: l10n.searchDocumentButton,
                  icon: const Icon(Icons.search),
                  onPressed: _openWholeDocumentSearch,
                ),
                IconButton(
                  key: const Key('reader_bookmarks_button'),
                  focusNode: _bookmarksFocusNode,
                  tooltip: l10n.bookmarksOpenButton,
                  icon: const Icon(Icons.bookmarks_outlined),
                  onPressed: _openBookmarksDialog,
                ),
                PopupMenuButton<_ReaderMenuAction>(
                  key: const Key('reader_more_menu'),
                  tooltip: l10n.readerMoreOptions,
                  icon: const Icon(Icons.more_vert),
                  onSelected: (action) {
                    switch (action) {
                      case _ReaderMenuAction.goToPage:
                        _openGoToPageDialog(returnFocus: _moreMenuFocusNode);
                      case _ReaderMenuAction.copyPageText:
                        _copyPageText();
                      case _ReaderMenuAction.settings:
                        _openSettings();
                      case _ReaderMenuAction.forgetPassword:
                        _forgetSavedPassword();
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<_ReaderMenuAction>>[
                    PopupMenuItem<_ReaderMenuAction>(
                      value: _ReaderMenuAction.goToPage,
                      child: Text(l10n.readerGoToPage),
                    ),
                    PopupMenuItem<_ReaderMenuAction>(
                      key: const Key('reader_menu_copy'),
                      value: _ReaderMenuAction.copyPageText,
                      enabled: canCopy,
                      child: Text(l10n.readerCopyPageText),
                    ),
                    PopupMenuItem<_ReaderMenuAction>(
                      key: const Key('reader_menu_settings'),
                      value: _ReaderMenuAction.settings,
                      child: Text(l10n.settingsTitle),
                    ),
                    if (_session.canForgetSavedPassword)
                      PopupMenuItem<_ReaderMenuAction>(
                        key: const Key('reader_menu_forget_password'),
                        value: _ReaderMenuAction.forgetPassword,
                        child: Text(l10n.forgetPasswordMenuLabel),
                      ),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_showFindBar) _buildFindBar(l10n, theme),
                  Expanded(child: _buildPageBody(l10n, theme, settings)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFindBar(AppLocalizations l10n, ThemeData theme) {
    final hasQuery = _findController.text.trim().isNotEmpty;
    final matchStatusText = !hasQuery
        ? ''
        : (_pageMatches.isEmpty
              ? l10n.findNoMatches
              : l10n.findMatchCounter(
                  _activeMatchIndex + 1,
                  _pageMatches.length,
                ));

    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 180, maxWidth: 320),
              child: TextField(
                key: const Key('find_on_page_field'),
                controller: _findController,
                focusNode: _findFieldFocusNode,
                onChanged: _onFindQueryChanged,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _stepFindMatch(1),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: l10n.findOnPageFieldLabel,
                ),
              ),
            ),
            if (matchStatusText.isNotEmpty)
              Text(
                matchStatusText,
                key: const Key('find_match_counter'),
                style: theme.textTheme.labelLarge,
              ),
            IconButton(
              key: const Key('find_prev_match'),
              tooltip: l10n.findPreviousMatch,
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: _pageMatches.isEmpty ? null : () => _stepFindMatch(-1),
            ),
            IconButton(
              key: const Key('find_next_match'),
              tooltip: l10n.findNextMatch,
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: _pageMatches.isEmpty ? null : () => _stepFindMatch(1),
            ),
            IconButton(
              key: const Key('find_close_button'),
              tooltip: l10n.commonClose,
              icon: const Icon(Icons.close),
              onPressed: _toggleFindBar,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageBody(
    AppLocalizations l10n,
    ThemeData theme,
    dynamic settings,
  ) {
    if (_isLoadingPage) {
      return Center(
        child: Semantics(
          label: l10n.readerLoadingPage,
          child: const CircularProgressIndicator(),
        ),
      );
    }

    final pageText = _pageText;
    if (pageText == null || !pageText.hasText) {
      final message = pageText?.status == PageTextStatus.ocrFailed
          ? l10n.readerOcrFailedMessage
          : l10n.readerEmptyPageMessage;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Focus(
            focusNode: _contentFocusNode,
            child: Text(
              message,
              key: const Key('reader_empty_page_message'),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final highlights = theme.extension<ReaderHighlightColors>();
    final fontSizePt = widget.controller.settings.fontSizePt;
    final activeMatch =
        (_activeMatchIndex >= 0 && _activeMatchIndex < _pageMatches.length)
        ? _pageMatches[_activeMatchIndex]
        : null;

    // Build per-paragraph match lookup so ListView.builder stays O(1) per item.
    final matchesByParagraph = <int, List<TextMatchRange>>{};
    final activeRangeIndexByParagraph = <int, int>{};
    for (final m in _pageMatches) {
      final list = matchesByParagraph.putIfAbsent(
        m.paragraphIndex,
        () => <TextMatchRange>[],
      );
      if (identical(m, activeMatch)) {
        activeRangeIndexByParagraph[m.paragraphIndex] = list.length;
      }
      list.add(m.range);
    }

    return ListView.builder(
      key: const Key('reader_paragraph_list'),
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      itemCount: pageText.paragraphs.length,
      itemBuilder: (context, index) {
        final paragraph = pageText.paragraphs[index];
        final isTarget = _focusedParagraphIndex == index;
        final focusNode = isTarget
            ? _targetParagraphFocusNode
            : (index == 0 ? _contentFocusNode : null);

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _ReaderParagraphTile(
            key: ValueKey<String>('page_${_currentPageIndex}_para_$index'),
            paragraphIndex: index,
            paragraph: paragraph,
            fontSizePt: fontSizePt,
            focusNode: focusNode,
            matches: matchesByParagraph[index] ?? const <TextMatchRange>[],
            activeMatchIndex: activeRangeIndexByParagraph[index],
            highlightColors: highlights,
          ),
        );
      },
    );
  }
}

/// Gate 1 validated paragraph widget (`ADR 0002`): explicit per-paragraph
/// `Directionality` + unscaled read-only multiline `TextField` styled as clean
/// prose with inline highlight span support.
class _ReaderParagraphTile extends StatefulWidget {
  const _ReaderParagraphTile({
    super.key,
    required this.paragraphIndex,
    required this.paragraph,
    required this.fontSizePt,
    required this.matches,
    required this.activeMatchIndex,
    required this.highlightColors,
    this.focusNode,
  });

  final int paragraphIndex;
  final Paragraph paragraph;
  final double fontSizePt;
  final List<TextMatchRange> matches;
  final int? activeMatchIndex;
  final ReaderHighlightColors? highlightColors;
  final FocusNode? focusNode;

  @override
  State<_ReaderParagraphTile> createState() => _ReaderParagraphTileState();
}

class _ReaderParagraphTileState extends State<_ReaderParagraphTile> {
  late final HighlightTextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = HighlightTextEditingController(
      text: widget.paragraph.text,
      matches: widget.matches,
      activeMatchIndex: widget.activeMatchIndex,
      highlightColors: widget.highlightColors,
    );
  }

  @override
  void didUpdateWidget(covariant _ReaderParagraphTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paragraph.text != widget.paragraph.text) {
      _controller.text = widget.paragraph.text;
    }
    _controller.updateHighlights(
      matches: widget.matches,
      activeMatchIndex: widget.activeMatchIndex,
      highlightColors: widget.highlightColors,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor =
        widget.highlightColors?.paragraphBorderColor ??
        theme.colorScheme.outlineVariant;

    return Directionality(
      key: Key('reader_paragraph_dir_${widget.paragraphIndex}'),
      textDirection: widget.paragraph.direction,
      child: MediaQuery.withNoTextScaling(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: TextField(
              key: Key('reader_paragraph_field_${widget.paragraphIndex}'),
              controller: _controller,
              focusNode: widget.focusNode,
              readOnly: true,
              maxLines: null,
              style: TextStyle(
                fontFamily: AppThemes.fontFamily,
                fontSize: widget.fontSizePt,
                height: AppThemes.readerLineHeight,
                color: theme.colorScheme.onSurface,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
