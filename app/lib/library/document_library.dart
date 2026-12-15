import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show TextDirection;

import 'package:crypto/crypto.dart';
import 'package:dalil_lite/library/credential_store.dart';
import 'package:dalil_lite/library/library_models.dart';
import 'package:dalil_lite/library/session_persistence.dart';
import 'package:dalil_lite/session/document_session.dart';
import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/session/pdfrx_pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Deep module owning all device-local persistent state:
/// - SQLite WAL database (`dalil_lite.db`, 5 tables incl. `app_settings`)
/// - Atomic content-addressed PDF storage (`pdfs/<sha256>.pdf`)
/// - Remembered passwords behind [CredentialStore]
/// - Active [DocumentSession] registry (guaranteeing close-before-delete)
class DocumentLibrary {
  DocumentLibrary._(
    this._rootDir,
    this._pdfsDir,
    this._db,
    this._pdfBackend,
    this._credentialStore,
    this.maxImportBytes,
    this._clock,
    this._random,
  );

  static const int defaultMaxImportBytes = 200 * 1024 * 1024;
  static const int schemaVersion = 1;
  static bool _ffiInitialized = false;

  final Directory _rootDir;
  final Directory _pdfsDir;
  final Database _db;
  final PdfBackend _pdfBackend;
  final CredentialStore _credentialStore;
  final int maxImportBytes;
  final DateTime Function() _clock;
  final Random? _random;

  final Map<String, Set<DocumentSession>> _activeSessions =
      <String, Set<DocumentSession>>{};
  bool _isClosed = false;

  Directory get rootDir => _rootDir;
  Directory get pdfsDir => _pdfsDir;
  bool get isClosed => _isClosed;

  int get activeSessionCount => _activeSessions.values.fold<int>(
    0,
    (sum, sessions) => sum + sessions.length,
  );

  /// Opens the [DocumentLibrary], initializes SQLite FFI (WAL + FK ON +
  /// `busy_timeout = 5000`), seeds `app_settings` on first run, and sweeps any
  /// stray `pdfs/*.tmp` files left by an interrupted import.
  static Future<DocumentLibrary> open({
    Directory? rootDir,
    PdfBackend? pdfBackend,
    CredentialStore? credentialStore,
    int maxImportBytes = defaultMaxImportBytes,
    DateTime Function()? clock,
    Random? random,
  }) async {
    if (!_ffiInitialized) {
      sqfliteFfiInit();
      _ffiInitialized = true;
    }

    final resolvedRoot = rootDir ?? await getApplicationSupportDirectory();
    await resolvedRoot.create(recursive: true);

    final pdfsDir = Directory(p.join(resolvedRoot.path, 'pdfs'));
    await pdfsDir.create(recursive: true);
    await _sweepStrayTempFiles(pdfsDir);

    final dbPath = p.join(resolvedRoot.path, 'dalil_lite.db');
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: false,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
          await database.execute('PRAGMA busy_timeout = 5000');
          await database.rawQuery('PRAGMA journal_mode = WAL');
        },
        onCreate: (database, version) async {
          await _createSchemaV1(database);
        },
      ),
    );

    return DocumentLibrary._(
      resolvedRoot,
      pdfsDir,
      db,
      pdfBackend ?? PdfrxPdfBackend(),
      credentialStore ?? SecureCredentialStore(),
      maxImportBytes,
      clock ?? (() => DateTime.now().toUtc()),
      random,
    );
  }

  static Future<void> _sweepStrayTempFiles(Directory pdfsDir) async {
    if (!await pdfsDir.exists()) return;
    await for (final entity in pdfsDir.list(followLinks: false)) {
      if (entity is File && entity.path.endsWith('.tmp')) {
        try {
          await entity.delete();
        } catch (_) {
          // Best-effort startup cleanup.
        }
      }
    }
  }

  static Future<void> _createSchemaV1(Database db) async {
    await db.execute('''
CREATE TABLE app_settings (
  id                       INTEGER PRIMARY KEY CHECK (id = 1),
  locale_code              TEXT CHECK (locale_code IN ('en', 'ar')),
  theme_mode               TEXT NOT NULL DEFAULT 'system' CHECK (theme_mode IN ('system', 'light', 'dark')),
  high_contrast            INTEGER NOT NULL DEFAULT 0,
  font_size_pt             REAL NOT NULL DEFAULT 18.0,
  auto_ocr_empty_pages     INTEGER NOT NULL DEFAULT 0,
  has_completed_onboarding INTEGER NOT NULL DEFAULT 0
)
''');

    await db.execute('''
CREATE TABLE library_documents (
  id             TEXT PRIMARY KEY,
  display_name   TEXT NOT NULL,
  page_count     INTEGER,
  added_at       TEXT NOT NULL,
  last_opened_at TEXT,
  file_name      TEXT NOT NULL
)
''');

    await db.execute('''
CREATE TABLE reading_positions (
  document_id    TEXT PRIMARY KEY REFERENCES library_documents(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,
  updated_at     TEXT NOT NULL
)
''');

    await db.execute('''
CREATE TABLE bookmarks (
  id             TEXT PRIMARY KEY,
  document_id    TEXT NOT NULL REFERENCES library_documents(id) ON DELETE CASCADE,
  page_index     INTEGER NOT NULL,
  label          TEXT NOT NULL,
  created_at     TEXT NOT NULL
)
''');

    await db.execute('''
CREATE TABLE ocr_pages (
  document_id     TEXT NOT NULL REFERENCES library_documents(id) ON DELETE CASCADE,
  page_index      INTEGER NOT NULL,
  status          TEXT NOT NULL CHECK (status IN ('ocrSuccess', 'ocrFailed')),
  paragraphs_json TEXT NOT NULL,
  updated_at      TEXT NOT NULL,
  PRIMARY KEY (document_id, page_index)
)
''');

    await db.execute(
      'CREATE INDEX idx_bookmarks_document ON bookmarks(document_id, page_index)',
    );

    await db.execute('INSERT INTO app_settings (id) VALUES (1)');
  }

  void _ensureOpen() {
    if (_isClosed) {
      throw StateError('DocumentLibrary is closed.');
    }
  }

  String pdfPathFor(String documentId) =>
      p.join(_pdfsDir.path, '$documentId.pdf');

  // -------------------------------------------------------------------------
  // Preferences (`app_settings`)
  // -------------------------------------------------------------------------

  Future<AppSettings> getSettings() async {
    _ensureOpen();
    final rows = await _db.query('app_settings', where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      await _db.execute('INSERT OR IGNORE INTO app_settings (id) VALUES (1)');
      return const AppSettings();
    }
    final row = rows.first;
    final rawFontSize = (row['font_size_pt'] as num?)?.toDouble() ?? 18.0;
    return AppSettings(
      localeCode: row['locale_code'] as String?,
      themeMode: _parseThemeMode(row['theme_mode'] as String?),
      highContrast: ((row['high_contrast'] as int?) ?? 0) != 0,
      fontSizePt: rawFontSize.clamp(
        AppSettings.minFontSizePt,
        AppSettings.maxFontSizePt,
      ),
      autoOcrEmptyPages: ((row['auto_ocr_empty_pages'] as int?) ?? 0) != 0,
      hasCompletedOnboarding:
          ((row['has_completed_onboarding'] as int?) ?? 0) != 0,
    );
  }

  Future<AppSettings> updateSettings(AppSettings settings) async {
    _ensureOpen();
    final locale = settings.localeCode;
    if (locale != null && locale != 'en' && locale != 'ar') {
      throw ArgumentError.value(
        locale,
        'localeCode',
        'Must be null, "en", or "ar".',
      );
    }

    final clampedFontSize = settings.fontSizePt.clamp(
      AppSettings.minFontSizePt,
      AppSettings.maxFontSizePt,
    );
    final normalized = settings.copyWith(fontSizePt: clampedFontSize);

    await _db.update('app_settings', <String, Object?>{
      'locale_code': normalized.localeCode,
      'theme_mode': normalized.themeMode.name,
      'high_contrast': normalized.highContrast ? 1 : 0,
      'font_size_pt': normalized.fontSizePt,
      'auto_ocr_empty_pages': normalized.autoOcrEmptyPages ? 1 : 0,
      'has_completed_onboarding': normalized.hasCompletedOnboarding ? 1 : 0,
    }, where: 'id = 1');
    return normalized;
  }

  // -------------------------------------------------------------------------
  // Import, self-heal, list, filter, rename, delete
  // -------------------------------------------------------------------------

  /// Path-based atomic single or batch PDF import (no picker dependency).
  Future<BatchImportResult> importFiles(List<String> paths) async {
    _ensureOpen();
    final results = <ImportItemResult>[];
    for (final sourcePath in paths) {
      results.add(await _importSingleFile(sourcePath));
    }
    return BatchImportResult(results);
  }

  Future<ImportItemResult> _importSingleFile(String sourcePath) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.fileNotFound,
        errorMessage: 'File not found.',
      );
    }

    final int fileLength;
    try {
      fileLength = await sourceFile.length();
    } catch (error) {
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.ioError,
        errorMessage: 'Unable to read file size: $error',
      );
    }

    if (fileLength > maxImportBytes) {
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.tooLarge,
        errorMessage: 'File exceeds the maximum allowed size.',
      );
    }

    final String contentHash;
    try {
      final digest = await sha256.bind(sourceFile.openRead()).first;
      contentHash = digest.toString().toLowerCase();
    } catch (error) {
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.ioError,
        errorMessage: 'Failed to hash PDF: $error',
      );
    }

    final targetPath = pdfPathFor(contentHash);
    final targetFile = File(targetPath);
    final tmpFile = File('$targetPath.tmp');

    // Duplicate check + self-heal if local PDF copy was deleted externally.
    final existing = await getDocument(contentHash);
    if (existing != null) {
      var selfHealed = false;
      if (!await targetFile.exists()) {
        try {
          await _atomicCopy(sourceFile, tmpFile, targetFile);
          selfHealed = true;
        } catch (error) {
          await _deleteIfExists(tmpFile);
          return ImportItemResult(
            sourcePath: sourcePath,
            status: ImportItemStatus.failed,
            failureReason: ImportFailureReason.ioError,
            errorMessage: 'Failed to restore missing copy: $error',
          );
        }
      }
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.duplicate,
        document: existing,
        selfHealed: selfHealed,
      );
    }

    // New document: atomic copy -> validate via PdfBackend -> insert row.
    try {
      await _atomicCopy(sourceFile, tmpFile, targetFile);
    } catch (error) {
      await _deleteIfExists(tmpFile);
      await _deleteIfExists(targetFile);
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.ioError,
        errorMessage: 'Failed to copy PDF into library: $error',
      );
    }

    int? validatedPageCount;
    try {
      final handle = await _pdfBackend.open(targetPath);
      try {
        validatedPageCount = handle.pageCount;
      } finally {
        await handle.close();
      }
    } on PdfOpenException catch (error) {
      if (error.reason == PdfOpenFailureReason.passwordRequired) {
        // Encrypted PDF: valid document, page count stays unknown until unlocked persistently.
        validatedPageCount = null;
      } else {
        await _deleteIfExists(targetFile);
        await _deleteIfExists(tmpFile);
        return ImportItemResult(
          sourcePath: sourcePath,
          status: ImportItemStatus.failed,
          failureReason: ImportFailureReason.invalidPdf,
          errorMessage: error.message,
        );
      }
    } catch (error) {
      await _deleteIfExists(targetFile);
      await _deleteIfExists(tmpFile);
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.invalidPdf,
        errorMessage: 'Invalid PDF: $error',
      );
    }

    final originalFileName = p.basename(sourcePath);
    final defaultTitle = _defaultDisplayName(originalFileName);
    final addedAt = _clock();
    final doc = LibraryDocument(
      id: contentHash,
      displayName: defaultTitle,
      pageCount: validatedPageCount,
      addedAt: addedAt,
      lastOpenedAt: null,
      fileName: originalFileName,
    );

    try {
      await _db.insert('library_documents', <String, Object?>{
        'id': doc.id,
        'display_name': doc.displayName,
        'page_count': doc.pageCount,
        'added_at': doc.addedAt.toIso8601String(),
        'last_opened_at': null,
        'file_name': doc.fileName,
      });
    } catch (error) {
      await _deleteIfExists(targetFile);
      return ImportItemResult(
        sourcePath: sourcePath,
        status: ImportItemStatus.failed,
        failureReason: ImportFailureReason.ioError,
        errorMessage: 'Failed to save document metadata: $error',
      );
    }

    return ImportItemResult(
      sourcePath: sourcePath,
      status: ImportItemStatus.imported,
      document: doc,
    );
  }

  static Future<void> _atomicCopy(
    File source,
    File tmpFile,
    File targetFile,
  ) async {
    await _deleteIfExists(tmpFile);
    final sink = tmpFile.openWrite();
    try {
      await sink.addStream(source.openRead());
      await sink.flush();
    } finally {
      await sink.close();
    }
    await tmpFile.rename(targetFile.path);
  }

  static Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  static String _defaultDisplayName(String fileName) {
    final trimmed = fileName.trim();
    if (trimmed.toLowerCase().endsWith('.pdf') && trimmed.length > 4) {
      final stem = trimmed.substring(0, trimmed.length - 4).trim();
      if (stem.isNotEmpty) return stem;
    }
    return trimmed.isEmpty ? 'Untitled' : trimmed;
  }

  Future<LibraryDocument?> getDocument(String documentId) async {
    _ensureOpen();
    final rows = await _db.query(
      'library_documents',
      where: 'id = ?',
      whereArgs: <Object?>[documentId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _documentFromRow(rows.first);
  }

  /// Lists all [LibraryDocument] entries ordered by most recently opened or
  /// added first (`COALESCE(last_opened_at, added_at) DESC`).
  ///
  /// When [query] is non-blank, filters titles using [DocumentText.matchesQuery].
  Future<List<LibraryDocument>> listDocuments({String? query}) async {
    _ensureOpen();
    final rows = await _db.rawQuery('''
SELECT id, display_name, page_count, added_at, last_opened_at, file_name
FROM library_documents
ORDER BY COALESCE(last_opened_at, added_at) DESC, added_at DESC, id ASC
''');
    final docs = rows.map(_documentFromRow).toList();
    if (query == null ||
        DocumentText.normalizeForSearch(query).trim().isEmpty) {
      return List<LibraryDocument>.unmodifiable(docs);
    }
    return List<LibraryDocument>.unmodifiable(
      docs.where((d) => DocumentText.matchesQuery(d.displayName, query)),
    );
  }

  /// Renames [documentId]; rejects blank names while allowing duplicate titles
  /// across distinct documents.
  Future<LibraryDocument> renameDocument(
    String documentId,
    String newDisplayName,
  ) async {
    _ensureOpen();
    final trimmed = newDisplayName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        newDisplayName,
        'newDisplayName',
        'Document title cannot be blank.',
      );
    }

    final updated = await _db.update(
      'library_documents',
      <String, Object?>{'display_name': trimmed},
      where: 'id = ?',
      whereArgs: <Object?>[documentId],
    );
    if (updated == 0) {
      throw DocumentNotFoundException(documentId);
    }
    return (await getDocument(documentId))!;
  }

  /// Closes any active [DocumentSession] for [documentId] first (preventing
  /// Windows file-lock errors), deletes the SQLite row (cascading child tables),
  /// deletes the local PDF copy, and removes any saved password.
  Future<void> deleteDocument(String documentId) async {
    _ensureOpen();

    final sessions = _activeSessions[documentId]?.toList() ?? const [];
    for (final session in sessions) {
      await session.close();
    }
    _activeSessions.remove(documentId);

    await _db.delete(
      'library_documents',
      where: 'id = ?',
      whereArgs: <Object?>[documentId],
    );

    final target = File(pdfPathFor(documentId));
    await _deleteIfExists(target);
    await _deleteIfExists(File('${target.path}.tmp'));

    try {
      await _credentialStore.deletePassword(documentId);
    } catch (_) {
      // Keystore cleanup failure must not block cascading library deletion.
    }
  }

  // -------------------------------------------------------------------------
  // Opening & tracking `DocumentSession`
  // -------------------------------------------------------------------------

  /// Opens a [LibraryDocument] and returns an active [DocumentSession].
  ///
  /// - Throws [DocumentNotFoundException] if [documentId] is not in SQLite.
  /// - Throws [MissingDocumentFileException] if `pdfs/<id>.pdf` is missing.
  /// - Catches OS credential-store read failures and treats them as "password
  ///   required" (never crashes).
  /// - Enforces [PersistenceMode]: unencrypted documents and encrypted documents
  ///   unlocked with a saved password or `rememberPassword: true` run in
  ///   [PersistenceMode.persistent]; encrypted documents unlocked with
  ///   `rememberPassword: false` run in [PersistenceMode.ephemeral] (zero
  ///   derived bytes written to disk).
  Future<DocumentSession> openDocument(
    String documentId, {
    String? password,
    bool rememberPassword = false,
    TextDirection fallbackDirection = TextDirection.ltr,
    Duration positionFlushDebounce = const Duration(seconds: 1),
  }) async {
    _ensureOpen();
    final existing = await getDocument(documentId);
    if (existing == null) {
      throw DocumentNotFoundException(documentId);
    }

    final pdfPath = pdfPathFor(documentId);
    if (!await File(pdfPath).exists()) {
      throw MissingDocumentFileException(existing);
    }

    String? effectivePassword = password;
    var usedSavedPassword = false;
    if (effectivePassword == null) {
      try {
        effectivePassword = await _credentialStore.readPassword(documentId);
        usedSavedPassword = effectivePassword != null;
      } catch (_) {
        // Keystore read failure (e.g., Android lock-screen reset) -> fall back
        // to prompting for password instead of crashing.
        effectivePassword = null;
        usedSavedPassword = false;
      }
    }

    final PdfDocumentHandle handle;
    try {
      handle = await _pdfBackend.open(pdfPath, password: effectivePassword);
    } on PdfOpenException catch (e) {
      if (usedSavedPassword && e.reason == PdfOpenFailureReason.wrongPassword) {
        try {
          await _credentialStore.deletePassword(documentId);
        } catch (_) {
          // Best-effort cleanup of stale saved credential.
        }
        throw const PdfOpenException(
          PdfOpenFailureReason.passwordRequired,
          'Saved password is no longer valid; password required.',
        );
      }
      rethrow;
    }

    try {
      final isEncrypted = effectivePassword != null;
      final PersistenceMode mode;
      if (!isEncrypted) {
        mode = PersistenceMode.persistent;
      } else if (usedSavedPassword || rememberPassword) {
        mode = PersistenceMode.persistent;
        if (rememberPassword && password != null) {
          await _credentialStore.writePassword(documentId, password);
        }
      } else {
        mode = PersistenceMode.ephemeral;
      }

      LibraryDocument sessionDoc = existing;
      var initialPageIndex = 0;

      if (mode == PersistenceMode.persistent) {
        final openedAt = _clock();
        await _db.update(
          'library_documents',
          <String, Object?>{
            'page_count': handle.pageCount,
            'last_opened_at': openedAt.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: <Object?>[documentId],
        );
        sessionDoc = existing.copyWith(
          pageCount: () => handle.pageCount,
          lastOpenedAt: () => openedAt,
        );

        final savedPos = await _bridge.loadReadingPosition(documentId);
        if (savedPos != null) {
          initialPageIndex = savedPos.clamp(0, handle.pageCount - 1);
        }
      }

      final session = DocumentSession(
        document: sessionDoc,
        pdfHandle: handle,
        persistence: _bridge,
        persistenceMode: mode,
        isEncrypted: isEncrypted,
        initialPageIndex: initialPageIndex,
        defaultFallbackDirection: fallbackDirection,
        positionFlushDebounce: positionFlushDebounce,
        clock: _clock,
        random: _random,
        onClosed: (closed) async {
          final set = _activeSessions[documentId];
          set?.remove(closed);
          if (set != null && set.isEmpty) {
            _activeSessions.remove(documentId);
          }
        },
      );

      _activeSessions
          .putIfAbsent(documentId, () => <DocumentSession>{})
          .add(session);
      return session;
    } catch (_) {
      await handle.close();
      rethrow;
    }
  }

  /// Closes all active [DocumentSession]s and the SQLite database.
  Future<void> close() async {
    if (_isClosed) return;
    final allSessions = _activeSessions.values
        .expand((s) => s)
        .toList(growable: false);
    for (final session in allSessions) {
      await session.close();
    }
    _activeSessions.clear();
    _isClosed = true;
    await _db.close();
  }

  late final _LibrarySessionBridge _bridge = _LibrarySessionBridge(this);

  static LibraryDocument _documentFromRow(Map<String, Object?> row) {
    final lastOpenedRaw = row['last_opened_at'] as String?;
    return LibraryDocument(
      id: row['id'] as String,
      displayName: row['display_name'] as String,
      pageCount: row['page_count'] as int?,
      addedAt: DateTime.parse(row['added_at'] as String),
      lastOpenedAt: lastOpenedRaw == null
          ? null
          : DateTime.parse(lastOpenedRaw),
      fileName: row['file_name'] as String,
    );
  }

  static AppThemeMode _parseThemeMode(String? raw) {
    for (final value in AppThemeMode.values) {
      if (value.name == raw) return value;
    }
    return AppThemeMode.system;
  }
}

class _LibrarySessionBridge implements SessionPersistenceBridge {
  _LibrarySessionBridge(this._library);

  final DocumentLibrary _library;

  @override
  Future<int?> loadReadingPosition(String documentId) async {
    final rows = await _library._db.query(
      'reading_positions',
      columns: const <String>['page_index'],
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['page_index'] as int;
  }

  @override
  Future<void> saveReadingPosition(String documentId, int pageIndex) async {
    if (_library._isClosed) return;
    await _library._db.insert('reading_positions', <String, Object?>{
      'document_id': documentId,
      'page_index': pageIndex,
      'updated_at': _library._clock().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<Bookmark>> listBookmarks(String documentId) async {
    final rows = await _library._db.query(
      'bookmarks',
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      orderBy: 'page_index ASC, created_at ASC',
    );
    return List<Bookmark>.unmodifiable(
      rows.map(
        (r) => Bookmark(
          id: r['id'] as String,
          documentId: r['document_id'] as String,
          pageIndex: r['page_index'] as int,
          label: r['label'] as String,
          createdAt: DateTime.parse(r['created_at'] as String),
        ),
      ),
    );
  }

  @override
  Future<void> insertBookmark(Bookmark bookmark) async {
    await _library._db.insert('bookmarks', <String, Object?>{
      'id': bookmark.id,
      'document_id': bookmark.documentId,
      'page_index': bookmark.pageIndex,
      'label': bookmark.label,
      'created_at': bookmark.createdAt.toIso8601String(),
    });
  }

  @override
  Future<void> updateBookmarkLabel(String bookmarkId, String label) async {
    await _library._db.update(
      'bookmarks',
      <String, Object?>{'label': label},
      where: 'id = ?',
      whereArgs: <Object?>[bookmarkId],
    );
  }

  @override
  Future<void> deleteBookmark(String bookmarkId) async {
    await _library._db.delete(
      'bookmarks',
      where: 'id = ?',
      whereArgs: <Object?>[bookmarkId],
    );
  }

  @override
  Future<Map<int, CachedOcrPage>> loadOcrPages(String documentId) async {
    final rows = await _library._db.query(
      'ocr_pages',
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
    );
    final map = <int, CachedOcrPage>{};
    for (final row in rows) {
      final pageIndex = row['page_index'] as int;
      final statusRaw = row['status'] as String;
      final status = statusRaw == 'ocrSuccess'
          ? PageTextStatus.ocrSuccess
          : PageTextStatus.ocrFailed;
      final decoded = jsonDecode(row['paragraphs_json'] as String) as List;
      final paragraphs = decoded
          .cast<Map<String, Object?>>()
          .map(Paragraph.fromJson)
          .toList();
      map[pageIndex] = CachedOcrPage(
        documentId: documentId,
        pageIndex: pageIndex,
        status: status,
        paragraphs: paragraphs,
        updatedAt: DateTime.parse(row['updated_at'] as String),
      );
    }
    return map;
  }

  @override
  Future<void> upsertOcrPage(CachedOcrPage page) async {
    final encoded = jsonEncode(
      page.paragraphs.map((p) => p.toJson()).toList(growable: false),
    );
    await _library._db.insert('ocr_pages', <String, Object?>{
      'document_id': page.documentId,
      'page_index': page.pageIndex,
      'status': page.status == PageTextStatus.ocrSuccess
          ? 'ocrSuccess'
          : 'ocrFailed',
      'paragraphs_json': encoded,
      'updated_at': page.updatedAt.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> deleteOcrPage(String documentId, int pageIndex) async {
    await _library._db.delete(
      'ocr_pages',
      where: 'document_id = ? AND page_index = ?',
      whereArgs: <Object?>[documentId, pageIndex],
    );
  }

  @override
  Future<void> forgetSavedPasswordData(String documentId) async {
    try {
      await _library._credentialStore.deletePassword(documentId);
    } catch (_) {
      // Proceed with wiping persisted SQLite rows even if keystore delete fails.
    }

    await _library._db.transaction((txn) async {
      await txn.update(
        'library_documents',
        <String, Object?>{'page_count': null},
        where: 'id = ?',
        whereArgs: <Object?>[documentId],
      );
      await txn.delete(
        'reading_positions',
        where: 'document_id = ?',
        whereArgs: <Object?>[documentId],
      );
      await txn.delete(
        'bookmarks',
        where: 'document_id = ?',
        whereArgs: <Object?>[documentId],
      );
      await txn.delete(
        'ocr_pages',
        where: 'document_id = ?',
        whereArgs: <Object?>[documentId],
      );
    });
  }
}
