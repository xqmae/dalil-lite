import 'dart:async';
import 'dart:math';
import 'dart:ui' show TextDirection;

import 'package:dalil_lite/library/library_models.dart';
import 'package:dalil_lite/library/session_persistence.dart';
import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';

/// Whether a [DocumentSession] persists derived artifacts to disk (`persistent`)
/// or keeps them strictly in memory for the current reading visit (`ephemeral`).
enum PersistenceMode { persistent, ephemeral }

/// Cooperative cancellation token for uncapped async operations such as
/// [DocumentSession.searchDocument].
class SearchCancellationToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
  }
}

/// A single search hit returned by [DocumentSession.searchDocument].
class DocumentSearchHit {
  const DocumentSearchHit({
    required this.pageIndex,
    required this.paragraphIndex,
    required this.range,
    required this.paragraphText,
  });

  final int pageIndex;
  final int paragraphIndex;
  final TextMatchRange range;
  final String paragraphText;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DocumentSearchHit &&
          pageIndex == other.pageIndex &&
          paragraphIndex == other.paragraphIndex &&
          range == other.range &&
          paragraphText == other.paragraphText;

  @override
  int get hashCode =>
      Object.hash(pageIndex, paragraphIndex, range, paragraphText);
}

/// Outcome of [DocumentSession.searchDocument].
class DocumentSearchResult {
  DocumentSearchResult({
    required this.query,
    required List<DocumentSearchHit> hits,
    required this.skippedScannedPages,
    required this.cancelled,
  }) : hits = List<DocumentSearchHit>.unmodifiable(hits);

  final String query;
  final List<DocumentSearchHit> hits;
  final int skippedScannedPages;
  final bool cancelled;
}

/// Generates an RFC 4122 UUIDv4 string using [Random.secure].
String generateUuidV4([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0F) | 0x40;
  bytes[8] = (bytes[8] & 0x3F) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}';
}

/// An unlocked, currently open `LibraryDocument` spanning a single reading
/// visit from open until close.
///
/// Returned by `DocumentLibrary.openDocument(...)`. Encapsulates
/// [PersistenceMode] so `ui/` never branches on `persistent` vs `ephemeral`
/// or touches SQLite / PDFium handles directly.
class DocumentSession {
  DocumentSession({
    required this._document,
    required this._pdfHandle,
    required this._persistence,
    required this._persistenceMode,
    required this.isEncrypted,
    required int initialPageIndex,
    required this._onClosed,
    this.defaultFallbackDirection = TextDirection.ltr,
    this.positionFlushDebounce = const Duration(seconds: 1),
    DateTime Function()? clock,
    this._random,
  }) : _clock = clock ?? (() => DateTime.now().toUtc()),
       _currentPageIndex = initialPageIndex.clamp(0, _pdfHandle.pageCount - 1);

  LibraryDocument _document;
  final PdfDocumentHandle _pdfHandle;
  final SessionPersistenceBridge _persistence;
  PersistenceMode _persistenceMode;
  final Future<void> Function(DocumentSession session) _onClosed;
  final DateTime Function() _clock;
  final Random? _random;

  final bool isEncrypted;
  final TextDirection defaultFallbackDirection;
  final Duration positionFlushDebounce;

  int _currentPageIndex;
  bool _positionDirty = false;
  Timer? _positionDebounceTimer;
  bool _isClosed = false;

  // In-memory backing stores used while in `PersistenceMode.ephemeral`.
  final List<Bookmark> _ephemeralBookmarks = <Bookmark>[];
  final Map<int, CachedOcrPage> _ephemeralOcrPages = <int, CachedOcrPage>{};

  LibraryDocument get document => _document;
  int get pageCount => _pdfHandle.pageCount;
  PersistenceMode get persistenceMode => _persistenceMode;
  bool get canForgetSavedPassword =>
      isEncrypted && _persistenceMode == PersistenceMode.persistent;
  int get currentPageIndex => _currentPageIndex;
  bool get isClosed => _isClosed;

  void _ensureOpen() {
    if (_isClosed) {
      throw StateError('DocumentSession is closed.');
    }
  }

  void _validatePageIndex(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= pageCount) {
      throw RangeError.range(pageIndex, 0, pageCount - 1, 'pageIndex');
    }
  }

  /// Moves the active reading position to 0-based [pageIndex].
  ///
  /// In [PersistenceMode.persistent], schedules a debounced SQLite write
  /// (`positionFlushDebounce`, default 1s); call [flushReadingPosition] to
  /// persist immediately on backgrounding or window close.
  void goToPage(int pageIndex) {
    _ensureOpen();
    _validatePageIndex(pageIndex);
    _currentPageIndex = pageIndex;

    if (_persistenceMode != PersistenceMode.persistent) {
      return;
    }

    _positionDirty = true;
    _positionDebounceTimer?.cancel();
    _positionDebounceTimer = Timer(positionFlushDebounce, () {
      unawaited(_flushIfPersistentAndOpen());
    });
  }

  Future<void> _flushIfPersistentAndOpen() async {
    if (_isClosed ||
        !_positionDirty ||
        _persistenceMode != PersistenceMode.persistent) {
      return;
    }
    final pageToSave = _currentPageIndex;
    _positionDirty = false;
    await _persistence.saveReadingPosition(_document.id, pageToSave);
  }

  /// Immediately flushes any pending reading position write to disk if in
  /// [PersistenceMode.persistent]. Strictly a no-op in `ephemeral` mode.
  Future<void> flushReadingPosition() async {
    _positionDebounceTimer?.cancel();
    _positionDebounceTimer = null;
    if (_isClosed ||
        !_positionDirty ||
        _persistenceMode != PersistenceMode.persistent) {
      return;
    }
    final pageToSave = _currentPageIndex;
    _positionDirty = false;
    await _persistence.saveReadingPosition(_document.id, pageToSave);
  }

  /// Loads [PageText] for 0-based [pageIndex], merging cached OCR outcomes
  /// (`ocrSuccess` overrides native text; `ocrFailed` on an empty page surfaces
  /// `ocrFailed` so Auto-OCR does not loop).
  Future<PageText> loadPage(
    int pageIndex, {
    TextDirection? fallbackDirection,
  }) async {
    _ensureOpen();
    _validatePageIndex(pageIndex);

    final cachedOcr = await getCachedOcr(pageIndex);
    if (cachedOcr != null && cachedOcr.status == PageTextStatus.ocrSuccess) {
      return PageText(
        pageIndex: pageIndex,
        paragraphs: cachedOcr.paragraphs,
        status: PageTextStatus.ocrSuccess,
      );
    }

    final lines = await _pdfHandle.loadTextLines(pageIndex);
    final nativePage = DocumentText.fromLines(
      pageIndex: pageIndex,
      lines: lines,
      fallbackDirection: fallbackDirection ?? defaultFallbackDirection,
    );

    if (nativePage.status == PageTextStatus.noText &&
        cachedOcr != null &&
        cachedOcr.status == PageTextStatus.ocrFailed) {
      return PageText(
        pageIndex: pageIndex,
        paragraphs: const <Paragraph>[],
        status: PageTextStatus.ocrFailed,
      );
    }

    return nativePage;
  }

  /// Returns cached OCR for 0-based [pageIndex] (from SQLite in `persistent`
  /// mode, or in-memory in `ephemeral` mode).
  Future<CachedOcrPage?> getCachedOcr(int pageIndex) async {
    _ensureOpen();
    _validatePageIndex(pageIndex);
    if (_persistenceMode == PersistenceMode.ephemeral) {
      return _ephemeralOcrPages[pageIndex];
    }
    final all = await _persistence.loadOcrPages(_document.id);
    return all[pageIndex];
  }

  /// Stores an OCR outcome (`ocrSuccess` or `ocrFailed`) respecting
  /// [PersistenceMode]. Used by Phase 4 (`T-14`) and tested in Phase 2.
  Future<void> saveOcrOutcome({
    required int pageIndex,
    required PageTextStatus status,
    required List<Paragraph> paragraphs,
  }) async {
    _ensureOpen();
    _validatePageIndex(pageIndex);
    if (status != PageTextStatus.ocrSuccess &&
        status != PageTextStatus.ocrFailed) {
      throw ArgumentError.value(
        status,
        'status',
        'OCR outcome must be ocrSuccess or ocrFailed.',
      );
    }

    final cached = CachedOcrPage(
      documentId: _document.id,
      pageIndex: pageIndex,
      status: status,
      paragraphs: paragraphs,
      updatedAt: _clock(),
    );

    if (_persistenceMode == PersistenceMode.ephemeral) {
      _ephemeralOcrPages[pageIndex] = cached;
      return;
    }
    await _persistence.upsertOcrPage(cached);
  }

  /// Discards any cached OCR outcome for [pageIndex] (`"Revert to PDF text"`).
  Future<void> revertOcrOutcome(int pageIndex) async {
    _ensureOpen();
    _validatePageIndex(pageIndex);
    if (_persistenceMode == PersistenceMode.ephemeral) {
      _ephemeralOcrPages.remove(pageIndex);
      return;
    }
    await _persistence.deleteOcrPage(_document.id, pageIndex);
  }

  /// Lists bookmarks for this session sorted by `pageIndex ASC, createdAt ASC`.
  Future<List<Bookmark>> listBookmarks() async {
    _ensureOpen();
    if (_persistenceMode == PersistenceMode.ephemeral) {
      final copy = List<Bookmark>.of(_ephemeralBookmarks)
        ..sort((a, b) {
          final cmp = a.pageIndex.compareTo(b.pageIndex);
          if (cmp != 0) return cmp;
          return a.createdAt.compareTo(b.createdAt);
        });
      return List<Bookmark>.unmodifiable(copy);
    }
    return _persistence.listBookmarks(_document.id);
  }

  /// Adds a bookmark at 0-based [pageIndex] (multiple bookmarks per page are
  /// allowed). Blank [label] defaults to `"Page <pageIndex + 1>"`.
  Future<Bookmark> addBookmark({
    required int pageIndex,
    required String label,
  }) async {
    _ensureOpen();
    _validatePageIndex(pageIndex);
    final trimmed = label.trim();
    final effectiveLabel = trimmed.isEmpty ? 'Page ${pageIndex + 1}' : trimmed;
    final bookmark = Bookmark(
      id: generateUuidV4(_random),
      documentId: _document.id,
      pageIndex: pageIndex,
      label: effectiveLabel,
      createdAt: _clock(),
    );

    if (_persistenceMode == PersistenceMode.ephemeral) {
      _ephemeralBookmarks.add(bookmark);
      return bookmark;
    }
    await _persistence.insertBookmark(bookmark);
    return bookmark;
  }

  /// Renames bookmark [bookmarkId]; rejects blank [newLabel].
  Future<void> renameBookmark(String bookmarkId, String newLabel) async {
    _ensureOpen();
    final trimmed = newLabel.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(newLabel, 'newLabel', 'Cannot be blank.');
    }

    if (_persistenceMode == PersistenceMode.ephemeral) {
      final idx = _ephemeralBookmarks.indexWhere((b) => b.id == bookmarkId);
      if (idx >= 0) {
        _ephemeralBookmarks[idx] = _ephemeralBookmarks[idx].copyWith(
          label: trimmed,
        );
      }
      return;
    }
    await _persistence.updateBookmarkLabel(bookmarkId, trimmed);
  }

  /// Deletes bookmark [bookmarkId].
  Future<void> deleteBookmark(String bookmarkId) async {
    _ensureOpen();
    if (_persistenceMode == PersistenceMode.ephemeral) {
      _ephemeralBookmarks.removeWhere((b) => b.id == bookmarkId);
      return;
    }
    await _persistence.deleteBookmark(bookmarkId);
  }

  /// Implements `"Forget saved password"` (SPEC §3, ARCHITECTURE §4):
  /// - Keeps the open session's current page, bookmarks, and OCR text in memory
  ///   for the remainder of this reading visit.
  /// - Deletes the saved password from the OS credential store, resets
  ///   `page_count = NULL`, wipes persisted `reading_positions`, `bookmarks`,
  ///   and `ocr_pages` rows from disk, and switches to [PersistenceMode.ephemeral].
  Future<void> forgetSavedPassword() async {
    _ensureOpen();
    _positionDebounceTimer?.cancel();
    _positionDebounceTimer = null;
    _positionDirty = false;

    if (_persistenceMode == PersistenceMode.persistent) {
      final existingBookmarks = await _persistence.listBookmarks(_document.id);
      final existingOcr = await _persistence.loadOcrPages(_document.id);
      _ephemeralBookmarks
        ..clear()
        ..addAll(existingBookmarks);
      _ephemeralOcrPages
        ..clear()
        ..addAll(existingOcr);
    }

    await _persistence.forgetSavedPasswordData(_document.id);
    _persistenceMode = PersistenceMode.ephemeral;
    _document = _document.copyWith(pageCount: () => null);
  }

  /// Uncapped, cancellable whole-document search across native PDF text and
  /// cached OCR text, yielding between pages so the UI stays responsive.
  Future<DocumentSearchResult> searchDocument(
    String query, {
    SearchCancellationToken? cancelToken,
    TextDirection? fallbackDirection,
  }) async {
    _ensureOpen();
    final normalizedQuery = DocumentText.normalizeForSearch(query);
    if (normalizedQuery.isEmpty) {
      return DocumentSearchResult(
        query: query,
        hits: const <DocumentSearchHit>[],
        skippedScannedPages: 0,
        cancelled: false,
      );
    }

    final cachedOcrMap = _persistenceMode == PersistenceMode.ephemeral
        ? Map<int, CachedOcrPage>.of(_ephemeralOcrPages)
        : await _persistence.loadOcrPages(_document.id);

    final hits = <DocumentSearchHit>[];
    var skippedScannedPages = 0;

    for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
      if (_isClosed || (cancelToken?.isCancelled ?? false)) {
        return DocumentSearchResult(
          query: query,
          hits: hits,
          skippedScannedPages: skippedScannedPages,
          cancelled: true,
        );
      }

      // Yield to the event loop between pages without crossing isolates.
      if (pageIndex > 0) {
        await Future<void>.delayed(Duration.zero);
        if (_isClosed || (cancelToken?.isCancelled ?? false)) {
          return DocumentSearchResult(
            query: query,
            hits: hits,
            skippedScannedPages: skippedScannedPages,
            cancelled: true,
          );
        }
      }

      final cachedOcr = cachedOcrMap[pageIndex];
      if (cachedOcr != null && cachedOcr.status == PageTextStatus.ocrSuccess) {
        final ocrPage = PageText(
          pageIndex: pageIndex,
          paragraphs: cachedOcr.paragraphs,
          status: PageTextStatus.ocrSuccess,
        );
        for (final match in DocumentText.findMatchesInPage(ocrPage, query)) {
          hits.add(
            DocumentSearchHit(
              pageIndex: pageIndex,
              paragraphIndex: match.paragraphIndex,
              range: match.range,
              paragraphText: ocrPage.paragraphs[match.paragraphIndex].text,
            ),
          );
        }
        continue;
      }

      final plain = await _pdfHandle.loadPlainText(pageIndex);
      if (plain.trim().isEmpty) {
        skippedScannedPages += 1;
        continue;
      }

      if (!DocumentText.matchesQuery(plain, query)) {
        continue;
      }

      final pageText = await loadPage(
        pageIndex,
        fallbackDirection: fallbackDirection,
      );
      for (final match in DocumentText.findMatchesInPage(pageText, query)) {
        hits.add(
          DocumentSearchHit(
            pageIndex: pageIndex,
            paragraphIndex: match.paragraphIndex,
            range: match.range,
            paragraphText: pageText.paragraphs[match.paragraphIndex].text,
          ),
        );
      }
    }

    return DocumentSearchResult(
      query: query,
      hits: hits,
      skippedScannedPages: skippedScannedPages,
      cancelled: false,
    );
  }

  /// Flushes any pending persistent reading position, closes the PDF handle,
  /// and unregisters from `DocumentLibrary`. Safe to call multiple times.
  Future<void> close() async {
    if (_isClosed) return;
    await flushReadingPosition();
    _isClosed = true;
    _positionDebounceTimer?.cancel();
    _positionDebounceTimer = null;
    try {
      await _pdfHandle.close();
    } finally {
      await _onClosed(this);
    }
  }
}
