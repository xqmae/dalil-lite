import 'package:dalil_lite/text/document_text.dart';

/// Structured failure reasons when opening a PDF via [PdfBackend].
enum PdfOpenFailureReason {
  passwordRequired,
  wrongPassword,
  invalidFile,
  unknown,
}

/// Exception thrown by [PdfBackend.open] when a PDF cannot be opened.
class PdfOpenException implements Exception {
  const PdfOpenException(this.reason, this.message, {this.cause});

  final PdfOpenFailureReason reason;
  final String message;
  final Object? cause;

  @override
  String toString() => 'PdfOpenException($reason): $message';
}

/// Internal seam of `session/` abstracting PDF document operations.
///
/// Implemented by `PdfrxPdfBackend` (native PDFium on Windows/Android) and
/// `FakePdfBackend` (in-memory adapter for non-native unit/widget tests).
abstract interface class PdfBackend {
  /// Opens the PDF at [filePath].
  ///
  /// Supplies [password] at most once; throws [PdfOpenException] with
  /// [PdfOpenFailureReason.passwordRequired], [PdfOpenFailureReason.wrongPassword],
  /// [PdfOpenFailureReason.invalidFile] (including `pageCount < 1`), or
  /// [PdfOpenFailureReason.unknown].
  Future<PdfDocumentHandle> open(String filePath, {String? password});

  /// Number of currently open document handles (used to assert zero leaks).
  int get openHandleCount;
}

/// An open PDF handle owned by a `DocumentSession` (or short-lived validator).
abstract interface class PdfDocumentHandle {
  int get pageCount;
  bool get isClosed;

  /// Extracts visual lines in top-down page coordinates for 0-based [pageIndex].
  Future<List<TextLine>> loadTextLines(int pageIndex);

  /// Extracts lightweight plain text for 0-based [pageIndex] (for whole-PDF search).
  Future<String> loadPlainText(int pageIndex);

  /// Idempotently closes the underlying PDF handle.
  Future<void> close();
}
