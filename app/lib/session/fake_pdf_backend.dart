import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';

/// In-memory synthetic PDF definition used by [FakePdfBackend].
class FakePdfDocumentData {
  const FakePdfDocumentData({
    required this.pages,
    this.password,
    this.isCorrupt = false,
  });

  final List<List<TextLine>> pages;
  final String? password;
  final bool isCorrupt;
}

/// In-memory [PdfBackend] adapter for non-native tests on Ubuntu and Windows.
///
/// Supports registering fixtures by exact file path OR by content SHA-256 hex
/// (so `DocumentLibrary` atomic copies to `pdfs/<sha256>.pdf` resolve cleanly
/// without touching native PDFium!).
class FakePdfBackend implements PdfBackend {
  final Map<String, FakePdfDocumentData> _byPath =
      <String, FakePdfDocumentData>{};
  final Map<String, FakePdfDocumentData> _bySha256 =
      <String, FakePdfDocumentData>{};
  int _openHandleCount = 0;

  @override
  int get openHandleCount => _openHandleCount;

  void registerPath(String path, FakePdfDocumentData data) {
    _byPath[path] = data;
  }

  /// Registers [data] by the SHA-256 of [bytes] (useful when testing
  /// `DocumentLibrary.importFiles` which hashes and copies files).
  String registerBytes(List<int> bytes, FakePdfDocumentData data) {
    final hash = sha256.convert(bytes).toString();
    _bySha256[hash] = data;
    return hash;
  }

  @override
  Future<PdfDocumentHandle> open(String filePath, {String? password}) async {
    FakePdfDocumentData? data = _byPath[filePath];
    if (data == null) {
      final file = File(filePath);
      if (!await file.exists()) {
        throw PdfOpenException(
          PdfOpenFailureReason.invalidFile,
          'File not found: $filePath',
        );
      }
      final bytes = await file.readAsBytes();
      final hash = sha256.convert(bytes).toString();
      data = _bySha256[hash];
      if (data == null) {
        throw PdfOpenException(
          PdfOpenFailureReason.invalidFile,
          'Unregistered or corrupt fake PDF: $filePath',
        );
      }
    }

    if (data.isCorrupt) {
      throw const PdfOpenException(
        PdfOpenFailureReason.invalidFile,
        'Corrupt fake PDF.',
      );
    }

    if (data.password != null) {
      if (password == null) {
        throw const PdfOpenException(
          PdfOpenFailureReason.passwordRequired,
          'Password required.',
        );
      }
      if (password != data.password) {
        throw const PdfOpenException(
          PdfOpenFailureReason.wrongPassword,
          'Wrong password.',
        );
      }
    }

    if (data.pages.isEmpty) {
      throw const PdfOpenException(
        PdfOpenFailureReason.invalidFile,
        'PDF has zero pages.',
      );
    }

    _openHandleCount += 1;
    return _FakePdfDocumentHandle(data.pages, () {
      _openHandleCount -= 1;
    });
  }
}

class _FakePdfDocumentHandle implements PdfDocumentHandle {
  _FakePdfDocumentHandle(this._pages, this._onClosed);

  final List<List<TextLine>> _pages;
  final void Function() _onClosed;
  bool _isClosed = false;

  @override
  int get pageCount => _pages.length;

  @override
  bool get isClosed => _isClosed;

  void _ensureOpenAndValidPage(int pageIndex) {
    if (_isClosed) {
      throw StateError('FakePdfDocumentHandle is closed.');
    }
    if (pageIndex < 0 || pageIndex >= _pages.length) {
      throw RangeError.index(pageIndex, _pages, 'pageIndex');
    }
  }

  @override
  Future<List<TextLine>> loadTextLines(int pageIndex) async {
    _ensureOpenAndValidPage(pageIndex);
    return List<TextLine>.unmodifiable(_pages[pageIndex]);
  }

  @override
  Future<String> loadPlainText(int pageIndex) async {
    _ensureOpenAndValidPage(pageIndex);
    return _pages[pageIndex].map((l) => l.text).join('\n');
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    _onClosed();
  }
}
