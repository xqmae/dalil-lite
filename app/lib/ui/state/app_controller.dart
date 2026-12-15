import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../../library/document_library.dart';
import '../../library/library_models.dart';
import '../../session/document_session.dart';

/// Seam over `file_picker` owned by `ui/` so widget tests never invoke native
/// OS file dialogs while production cleans up Android cached picks reliably.
abstract class PdfPickerAdapter {
  /// Returns selected file paths, or an empty list if cancelled.
  Future<List<String>> pickPdfPaths();

  /// Clears plugin-managed temporary picker files (no-op on platforms where
  /// unsupported).
  Future<void> clearTemporaryFiles();
}

class FilePickerPdfAdapter implements PdfPickerAdapter {
  const FilePickerPdfAdapter();

  @override
  Future<List<String>> pickPdfPaths() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['pdf'],
    );
    return files
        .map((file) => file.path)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<void> clearTemporaryFiles() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (e) {
      debugPrint('file_picker clearTemporaryFiles failed: $e');
    }
  }
}

/// Root UI state coordinator holding [DocumentLibrary], persistent
/// [AppSettings], the filtered library list, and a reference to any currently
/// open [DocumentSession] so app-exit / background lifecycle hooks can flush
/// reading position immediately.
class AppController extends ChangeNotifier {
  AppController({
    required this.library,
    PdfPickerAdapter? picker,
    AppSettings initialSettings = const AppSettings(),
    this._platformOverride,
  }) : picker = picker ?? const FilePickerPdfAdapter(),
       _settings = initialSettings;

  final DocumentLibrary library;
  final PdfPickerAdapter picker;
  final TargetPlatform? _platformOverride;

  AppSettings _settings;
  List<LibraryDocument> _allDocuments = const <LibraryDocument>[];
  List<LibraryDocument> _visibleDocuments = const <LibraryDocument>[];
  String _libraryQuery = '';
  bool _isInitialized = false;
  bool _isImporting = false;
  DocumentSession? _activeSession;

  AppSettings get settings => _settings;
  List<LibraryDocument> get allDocuments => _allDocuments;
  List<LibraryDocument> get visibleDocuments => _visibleDocuments;
  String get libraryQuery => _libraryQuery;
  bool get isInitialized => _isInitialized;
  bool get isImporting => _isImporting;
  bool get hasAnyDocuments => _allDocuments.isNotEmpty;
  DocumentSession? get activeSession => _activeSession;

  Locale? get locale {
    final code = _settings.localeCode;
    return code == null ? null : Locale(code);
  }

  TargetPlatform get platform => _platformOverride ?? defaultTargetPlatform;

  Future<void> initialize() async {
    if (platform == TargetPlatform.android) {
      await picker.clearTemporaryFiles();
    }
    _settings = await library.getSettings();
    await _reloadDocuments();
    _isInitialized = true;
    notifyListeners();
  }

  void attachActiveSession(DocumentSession? session) {
    _activeSession = session;
  }

  Future<void> flushActiveSession() async {
    final session = _activeSession;
    if (session != null && !session.isClosed) {
      await session.flushReadingPosition();
    }
  }

  Future<void> refreshDocuments() async {
    await _reloadDocuments();
    notifyListeners();
  }

  Future<void> _reloadDocuments() async {
    _allDocuments = await library.listDocuments();
    if (_libraryQuery.trim().isEmpty) {
      _visibleDocuments = _allDocuments;
    } else {
      _visibleDocuments = await library.listDocuments(query: _libraryQuery);
    }
  }

  Future<void> setLibraryQuery(String query) async {
    _libraryQuery = query;
    await _reloadDocuments();
    notifyListeners();
  }

  Future<BatchImportResult?> importFromPicker() async {
    if (_isImporting) return null;
    _isImporting = true;
    notifyListeners();
    try {
      final paths = await picker.pickPdfPaths();
      if (paths.isEmpty) return null;
      final result = await library.importFiles(paths);
      await _reloadDocuments();
      return result;
    } finally {
      if (platform == TargetPlatform.android) {
        await picker.clearTemporaryFiles();
      }
      _isImporting = false;
      notifyListeners();
    }
  }

  Future<LibraryDocument> renameDocument(
    String documentId,
    String newDisplayName,
  ) async {
    final renamed = await library.renameDocument(documentId, newDisplayName);
    await _reloadDocuments();
    notifyListeners();
    return renamed;
  }

  Future<void> deleteDocument(String documentId) async {
    await library.deleteDocument(documentId);
    await _reloadDocuments();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    _settings = await library.updateSettings(next);
    notifyListeners();
  }

  Future<void> setLocaleCode(String? localeCode) async {
    await updateSettings(_settings.copyWith(localeCode: () => localeCode));
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    await updateSettings(_settings.copyWith(themeMode: mode));
  }

  Future<void> setHighContrast(bool enabled) async {
    await updateSettings(_settings.copyWith(highContrast: enabled));
  }

  Future<void> setFontSizePt(double points) async {
    await updateSettings(_settings.copyWith(fontSizePt: points));
  }

  Future<void> setAutoOcrEmptyPages(bool enabled) async {
    await updateSettings(_settings.copyWith(autoOcrEmptyPages: enabled));
  }

  Future<void> completeOnboarding() async {
    await updateSettings(_settings.copyWith(hasCompletedOnboarding: true));
  }
}
