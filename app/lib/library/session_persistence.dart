import 'package:dalil_lite/library/library_models.dart';

/// Internal persistence bridge owned by `DocumentLibrary` and injected into
/// `DocumentSession` so `session/` never touches raw SQLite tables or
/// `CredentialStore` directly.
abstract interface class SessionPersistenceBridge {
  Future<int?> loadReadingPosition(String documentId);
  Future<void> saveReadingPosition(String documentId, int pageIndex);

  Future<List<Bookmark>> listBookmarks(String documentId);
  Future<void> insertBookmark(Bookmark bookmark);
  Future<void> updateBookmarkLabel(String bookmarkId, String label);
  Future<void> deleteBookmark(String bookmarkId);

  Future<Map<int, CachedOcrPage>> loadOcrPages(String documentId);
  Future<void> upsertOcrPage(CachedOcrPage page);
  Future<void> deleteOcrPage(String documentId, int pageIndex);

  /// Deletes the saved password in the OS credential store, resets
  /// `library_documents.page_count = NULL`, and deletes persisted
  /// `reading_positions`, `bookmarks`, and `ocr_pages` rows for [documentId].
  Future<void> forgetSavedPasswordData(String documentId);
}
