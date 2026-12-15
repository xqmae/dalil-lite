import 'package:dalil_lite/text/document_text.dart';

/// Persisted light/dark preference (orthogonal to `highContrast`).
enum AppThemeMode { system, light, dark }

/// Single-row persisted user preferences (`app_settings` table, `id = 1`).
class AppSettings {
  const AppSettings({
    this.localeCode,
    this.themeMode = AppThemeMode.system,
    this.highContrast = false,
    this.fontSizePt = 18.0,
    this.autoOcrEmptyPages = false,
    this.hasCompletedOnboarding = false,
  });

  static const double minFontSizePt = 18.0;
  static const double maxFontSizePt = 32.0;

  /// `null` follows OS locale; otherwise `'en'` or `'ar'`.
  final String? localeCode;
  final AppThemeMode themeMode;
  final bool highContrast;
  final double fontSizePt;
  final bool autoOcrEmptyPages;
  final bool hasCompletedOnboarding;

  AppSettings copyWith({
    String? Function()? localeCode,
    AppThemeMode? themeMode,
    bool? highContrast,
    double? fontSizePt,
    bool? autoOcrEmptyPages,
    bool? hasCompletedOnboarding,
  }) {
    return AppSettings(
      localeCode: localeCode != null ? localeCode() : this.localeCode,
      themeMode: themeMode ?? this.themeMode,
      highContrast: highContrast ?? this.highContrast,
      fontSizePt: fontSizePt ?? this.fontSizePt,
      autoOcrEmptyPages: autoOcrEmptyPages ?? this.autoOcrEmptyPages,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          localeCode == other.localeCode &&
          themeMode == other.themeMode &&
          highContrast == other.highContrast &&
          fontSizePt == other.fontSizePt &&
          autoOcrEmptyPages == other.autoOcrEmptyPages &&
          hasCompletedOnboarding == other.hasCompletedOnboarding;

  @override
  int get hashCode => Object.hash(
    localeCode,
    themeMode,
    highContrast,
    fontSizePt,
    autoOcrEmptyPages,
    hasCompletedOnboarding,
  );
}

/// A PDF imported into the `DocumentLibrary`, uniquely identified by its
/// lowercase 64-character SHA-256 content hash.
class LibraryDocument {
  const LibraryDocument({
    required this.id,
    required this.displayName,
    required this.pageCount,
    required this.addedAt,
    required this.lastOpenedAt,
    required this.fileName,
  });

  final String id;
  final String displayName;

  /// `null` for password-protected documents unless persisted via `"Remember password"`.
  final int? pageCount;
  final DateTime addedAt;
  final DateTime? lastOpenedAt;
  final String fileName;

  LibraryDocument copyWith({
    String? displayName,
    int? Function()? pageCount,
    DateTime? Function()? lastOpenedAt,
  }) {
    return LibraryDocument(
      id: id,
      displayName: displayName ?? this.displayName,
      pageCount: pageCount != null ? pageCount() : this.pageCount,
      addedAt: addedAt,
      lastOpenedAt: lastOpenedAt != null ? lastOpenedAt() : this.lastOpenedAt,
      fileName: fileName,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LibraryDocument &&
          id == other.id &&
          displayName == other.displayName &&
          pageCount == other.pageCount &&
          addedAt == other.addedAt &&
          lastOpenedAt == other.lastOpenedAt &&
          fileName == other.fileName;

  @override
  int get hashCode =>
      Object.hash(id, displayName, pageCount, addedAt, lastOpenedAt, fileName);
}

/// A named bookmark on a 0-based [pageIndex] within a [LibraryDocument].
class Bookmark {
  const Bookmark({
    required this.id,
    required this.documentId,
    required this.pageIndex,
    required this.label,
    required this.createdAt,
  });

  final String id;
  final String documentId;
  final int pageIndex;
  final String label;
  final DateTime createdAt;

  Bookmark copyWith({String? label}) => Bookmark(
    id: id,
    documentId: documentId,
    pageIndex: pageIndex,
    label: label ?? this.label,
    createdAt: createdAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Bookmark &&
          id == other.id &&
          documentId == other.documentId &&
          pageIndex == other.pageIndex &&
          label == other.label &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, documentId, pageIndex, label, createdAt);
}

/// Cached on-device OCR outcome for a single page (`ocr_pages` table).
class CachedOcrPage {
  CachedOcrPage({
    required this.documentId,
    required this.pageIndex,
    required this.status,
    required List<Paragraph> paragraphs,
    required this.updatedAt,
  }) : assert(
         status == PageTextStatus.ocrSuccess ||
             status == PageTextStatus.ocrFailed,
       ),
       paragraphs = List<Paragraph>.unmodifiable(paragraphs);

  final String documentId;
  final int pageIndex;
  final PageTextStatus status;
  final List<Paragraph> paragraphs;
  final DateTime updatedAt;
}

enum ImportItemStatus { imported, duplicate, failed }

enum ImportFailureReason { fileNotFound, tooLarge, invalidPdf, ioError }

class ImportItemResult {
  const ImportItemResult({
    required this.sourcePath,
    required this.status,
    this.document,
    this.selfHealed = false,
    this.failureReason,
    this.errorMessage,
  });

  final String sourcePath;
  final ImportItemStatus status;
  final LibraryDocument? document;
  final bool selfHealed;
  final ImportFailureReason? failureReason;
  final String? errorMessage;
}

class BatchImportResult {
  BatchImportResult(List<ImportItemResult> items)
    : items = List<ImportItemResult>.unmodifiable(items);

  final List<ImportItemResult> items;

  int get importedCount =>
      items.where((i) => i.status == ImportItemStatus.imported).length;
  int get duplicateCount =>
      items.where((i) => i.status == ImportItemStatus.duplicate).length;
  int get failedCount =>
      items.where((i) => i.status == ImportItemStatus.failed).length;
}

/// Thrown when opening a [LibraryDocument] whose local PDF copy was deleted
/// externally (UI offers `"Remove from library"` or `"Back to library"`).
class MissingDocumentFileException implements Exception {
  const MissingDocumentFileException(this.document);

  final LibraryDocument document;

  @override
  String toString() =>
      'MissingDocumentFileException: local copy missing for ${document.id}';
}

/// Thrown when referencing a `documentId` that does not exist in SQLite.
class DocumentNotFoundException implements Exception {
  const DocumentNotFoundException(this.documentId);

  final String documentId;

  @override
  String toString() => 'DocumentNotFoundException: $documentId';
}
