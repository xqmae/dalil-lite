import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:pdfrx/pdfrx.dart';

/// Production [PdfBackend] backed by `pdfrx` (PDFium FFI).
///
/// Follows Gate 2 (`docs/adr/0003-gate2-arabic-extraction.md`):
/// - Supplies [password] at most once to `pdfrx`'s retrying `passwordProvider`.
/// - Rejects 0-page PDFs (`pageCount < 1`) and disposes native handles cleanly.
/// - Builds top-down [TextLine]s from `page.loadText()` (`PdfPageRawText` +
///   `charRects`) rather than `loadStructuredText().fragments`, avoiding
///   diacritic shattering on vocalized Arabic PDFs.
class PdfrxPdfBackend implements PdfBackend {
  int _openHandleCount = 0;

  @override
  int get openHandleCount => _openHandleCount;

  @override
  Future<PdfDocumentHandle> open(String filePath, {String? password}) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw PdfOpenException(
        PdfOpenFailureReason.invalidFile,
        'PDF file does not exist: $filePath',
      );
    }

    var passwordPromptCount = 0;
    try {
      final document = await PdfDocument.openFile(
        filePath,
        firstAttemptByEmptyPassword: password == null,
        passwordProvider: () {
          passwordPromptCount += 1;
          if (password == null) {
            return null;
          }
          if (passwordPromptCount == 1) {
            return password;
          }
          return null;
        },
      );

      if (document.pages.isEmpty) {
        await document.dispose();
        throw const PdfOpenException(
          PdfOpenFailureReason.invalidFile,
          'PDF document contains zero pages.',
        );
      }

      _openHandleCount += 1;
      return _PdfrxDocumentHandle(document, () {
        _openHandleCount -= 1;
      });
    } on PdfOpenException {
      rethrow;
    } catch (error) {
      if (password == null && passwordPromptCount > 0) {
        throw PdfOpenException(
          PdfOpenFailureReason.passwordRequired,
          'PDF requires a password.',
          cause: error,
        );
      }
      if (password != null &&
          (passwordPromptCount >= 2 || _looksLikePasswordError(error))) {
        throw PdfOpenException(
          PdfOpenFailureReason.wrongPassword,
          'Incorrect PDF password.',
          cause: error,
        );
      }
      if (_looksLikeFormatOrInvalidError(error)) {
        throw PdfOpenException(
          PdfOpenFailureReason.invalidFile,
          'Invalid or corrupt PDF file.',
          cause: error,
        );
      }
      throw PdfOpenException(
        PdfOpenFailureReason.unknown,
        'Failed to open PDF: $error',
        cause: error,
      );
    }
  }

  static bool _looksLikePasswordError(Object error) {
    if (error is PdfException) {
      // FPDF_ERR_PASSWORD == 4 in PDFium.
      if (error.errorCode == 4) return true;
      return error.message.toLowerCase().contains('password');
    }
    return error.toString().toLowerCase().contains('password');
  }

  static bool _looksLikeFormatOrInvalidError(Object error) {
    if (error is PdfException) {
      // FPDF_ERR_FILE(2), FPDF_ERR_FORMAT(3), FPDF_ERR_SECURITY(5), FPDF_ERR_PAGE(6)
      final code = error.errorCode;
      if (code != null && (code == 2 || code == 3 || code == 5 || code == 6)) {
        return true;
      }
      final msg = error.message.toLowerCase();
      return msg.contains('format') ||
          msg.contains('invalid') ||
          msg.contains('corrupt') ||
          msg.contains('failed to open') ||
          msg.contains('failed to load');
    }
    return false;
  }
}

class _PdfrxDocumentHandle implements PdfDocumentHandle {
  _PdfrxDocumentHandle(this._document, this._onClosed)
    : pageCount = _document.pages.length;

  final PdfDocument _document;
  final void Function() _onClosed;
  bool _isClosed = false;

  @override
  final int pageCount;

  @override
  bool get isClosed => _isClosed;

  void _ensureOpenAndValidPage(int pageIndex) {
    if (_isClosed) {
      throw StateError('PdfDocumentHandle is closed.');
    }
    if (pageIndex < 0 || pageIndex >= pageCount) {
      throw RangeError.index(pageIndex, _document.pages, 'pageIndex');
    }
  }

  @override
  Future<List<TextLine>> loadTextLines(int pageIndex) async {
    _ensureOpenAndValidPage(pageIndex);
    final page = _document.pages[pageIndex];
    final raw = await page.loadText();
    if (raw == null || raw.fullText.trim().isEmpty) {
      return const <TextLine>[];
    }
    return extractLinesFromRawForTest(
      pageHeight: page.height,
      fullText: raw.fullText,
      charRects: raw.charRects,
    );
  }

  @override
  Future<String> loadPlainText(int pageIndex) async {
    _ensureOpenAndValidPage(pageIndex);
    final page = _document.pages[pageIndex];
    final raw = await page.loadText();
    if (raw == null || raw.fullText.trim().isEmpty) {
      return '';
    }
    // Fast path for pages without Arabic letters: avoid geometry grouping.
    if (!raw.fullText.codeUnits.any(_isArabicLetter)) {
      return raw.fullText.replaceAll('\u0002', '');
    }
    final lines = extractLinesFromRawForTest(
      pageHeight: page.height,
      fullText: raw.fullText,
      charRects: raw.charRects,
    );
    return lines.map((line) => line.text).join('\n');
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    try {
      await _document.dispose();
    } finally {
      _onClosed();
    }
  }
}

// ---------------------------------------------------------------------------
// Gate 2 raw-PDFium line extractor (ADR 0003)
// ---------------------------------------------------------------------------

enum _ArabicExtractionMode {
  /// English or clean logical-order Arabic stream (preserve stream + spaces).
  directLogical,

  /// Clean visual-LTR Arabic stream with intact lines & explicit spaces
  /// (preserve spaces & cluster order, reverse Arabic words + RTL token order).
  visualLtrStream,

  /// Diacritic-shattered stream (e.g. Chromium/Skia `/ActualText` with floating
  /// `Td` mark jumps): reconstruct lines, reunite split `[base + marks]`, and
  /// infer word spaces without inflating normal Arabic letters.
  diacriticGeometry,
}

bool _isTashkil(int c) => (c >= 0x064B && c <= 0x065F) || c == 0x0670;

bool _isArabicLetter(int c) =>
    (c >= 0x0620 && c <= 0x064A) ||
    (c >= 0x066E && c <= 0x06D5) ||
    (c >= 0x0750 && c <= 0x077F) ||
    (c >= 0x08A0 && c <= 0x08FF) ||
    (c >= 0xFB50 && c <= 0xFDFF) ||
    (c >= 0xFE70 && c <= 0xFEFF);

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

bool _isLatinOrDigit(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || _isDigit(c);

bool _isAttachPunct(int c) =>
    c == 0x2E || // .
    c == 0x2C || // ,
    c == 0x3A || // :
    c == 0x3B || // ;
    c == 0x21 || // !
    c == 0x3F || // ?
    c == 0x2D || // -
    c == 0x060C || // ،
    c == 0x061B || // ؛
    c == 0x061F; // ؟

bool _isWordFinalOnlyArabicBase(int code) =>
    code == 0x0629 || // ة (Ta Marbuta)
    code == 0x0649; // ى (Alef Maqsura)

/// Mirrors paired brackets ONLY when they are inverted (visual-LTR encoding of
/// an RTL parenthesized expression such as `)42(` or `]1[`), so normal LTR
/// expressions like `(1.0)` inside `Dalil Lite (1.0)` are never flipped.
String _fixInvertedRtlBrackets(String input) {
  final hasInverted =
      RegExp(r'\)\s*[^()]+\s*\(').hasMatch(input) ||
      RegExp(r'\]\s*[^\[\]]+\s*\[').hasMatch(input) ||
      RegExp(r'»\s*[^«»]+\s*«').hasMatch(input);
  if (!hasInverted) return input;
  return _mirrorRtlBrackets(input);
}

String _mirrorRtlBrackets(String input) {
  return input.replaceAllMapped(RegExp(r'[()\[\]{}«»]'), (m) {
    return switch (m.group(0)) {
      '(' => ')',
      ')' => '(',
      '[' => ']',
      ']' => '[',
      '{' => '}',
      '}' => '{',
      '«' => '»',
      '»' => '«',
      _ => m.group(0)!,
    };
  });
}

/// Exposed for pure-Dart unit testing of Arabic extraction classification and
/// ordering across logical-order, visual-LTR, and diacritic-shattered PDFs.
@visibleForTesting
List<TextLine> extractLinesFromRawForTest({
  required double pageHeight,
  required String fullText,
  required List<PdfRect> charRects,
}) {
  if (fullText.isEmpty || fullText.length != charRects.length) {
    return const <TextLine>[];
  }

  final hasArabic = fullText.codeUnits.any(_isArabicLetter);
  if (!hasArabic) {
    return _extractDirectStreamLines(pageHeight, fullText, charRects);
  }

  final mode = _classifyArabicStream(fullText, charRects);
  return switch (mode) {
    _ArabicExtractionMode.directLogical => _extractDirectStreamLines(
      pageHeight,
      fullText,
      charRects,
    ),
    _ArabicExtractionMode.visualLtrStream => _extractVisualLtrStreamLines(
      pageHeight,
      fullText,
      charRects,
    ),
    _ArabicExtractionMode.diacriticGeometry => _reconstructArabicGeometryLines(
      pageHeight,
      fullText,
      charRects,
    ),
  };
}

/// Classifies an Arabic PDFium stream into:
/// - [directLogical]: clean logical-order RTL stream (Word, XeLaTeX, InDesign,
///   Google Docs) — never routed into geometry reconstruction!
/// - [visualLtrStream]: clean visual-LTR stream with intact lines and real
///   spaces (older Word/pdftex/Presentation Forms) — reorders tokens while
///   preserving explicit spaces and cluster order.
/// - [diacriticGeometry]: diacritic-shattered stream (Chromium/Skia
///   `/ActualText` with floating `Td` marks).
_ArabicExtractionMode _classifyArabicStream(String text, List<PdfRect> rects) {
  var visualLtrPairs = 0;
  var logicalRtlPairs = 0;
  var leadingMarkFragments = 0;

  var startOfLine = true;
  int? prevArabicIdx;
  final arabicHeights = <double>[];

  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0A || code == 0x0D) {
      startOfLine = true;
      prevArabicIdx = null;
      continue;
    }
    if (code == 0x20 || code == 0x09 || code == 0xA0) {
      prevArabicIdx = null;
      continue;
    }
    if (startOfLine && _isTashkil(code)) {
      leadingMarkFragments += 1;
    }
    startOfLine = false;

    if (_isArabicLetter(code) && rects[i].isNotEmpty) {
      final h = (rects[i].top - rects[i].bottom).abs();
      if (h > 0) arabicHeights.add(h);

      if (prevArabicIdx != null) {
        final prevBox = rects[prevArabicIdx];
        final curBox = rects[i];
        final sameLineY = (curBox.top - prevBox.top).abs() < 6.0;
        if (sameLineY) {
          final dx = curBox.center.x - prevBox.center.x;
          if (dx > 0.5) {
            visualLtrPairs += 1;
          } else if (dx < -0.5) {
            logicalRtlPairs += 1;
          }
        }
      }
      prevArabicIdx = i;
    }
  }

  // Check for true horizontal line-shattering: consecutive `\n`-separated
  // fragments that strongly overlap vertically (> 40% of smaller height) AND
  // sit side-by-side horizontally (minimal X overlap). Stacked single-spaced
  // lines do NOT trigger this check.
  var horizontalShatterBreaks = 0;
  double? prevBot;
  double? prevTop;
  double? prevLeft;
  double? prevRight;
  var curBot = double.infinity;
  var curTop = double.negativeInfinity;
  var curLeft = double.infinity;
  var curRight = double.negativeInfinity;

  void finishLineSpan() {
    if (curBot.isFinite && curTop.isFinite) {
      if (prevBot != null && prevTop != null) {
        final yOverlap =
            math.min(prevTop!, curTop) - math.max(prevBot!, curBot);
        final minH = math.min(prevTop! - prevBot!, curTop - curBot);
        final xOverlap =
            math.min(prevRight!, curRight) - math.max(prevLeft!, curLeft);
        if (minH > 0 && yOverlap > minH * 0.40 && xOverlap < 4.0) {
          horizontalShatterBreaks += 1;
        }
      }
      prevBot = curBot;
      prevTop = curTop;
      prevLeft = curLeft;
      prevRight = curRight;
    }
    curBot = double.infinity;
    curTop = double.negativeInfinity;
    curLeft = double.infinity;
    curRight = double.negativeInfinity;
  }

  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0A) {
      finishLineSpan();
      continue;
    }
    if (code == 0x0D || code == 0x20 || code == 0x09 || code == 0xA0) continue;
    final r = rects[i];
    if (r.isNotEmpty) {
      if (r.bottom < curBot) curBot = r.bottom;
      if (r.top > curTop) curTop = r.top;
      if (r.left < curLeft) curLeft = r.left;
      if (r.right > curRight) curRight = r.right;
    }
  }
  finishLineSpan();

  // Check whether a noticeable fraction of Arabic base glyphs are tiny floating
  // diacritic boxes (< 38% of cap height), which is the Skia `/ActualText`
  // signature.
  var floatingProxyRatio = 0.0;
  if (arabicHeights.length >= 6) {
    final sorted = List<double>.of(arabicHeights)..sort();
    final capH = sorted[(sorted.length * 3) ~/ 4];
    if (capH >= 7.0) {
      final tinyCount = sorted.where((h) => h < capH * 0.38).length;
      floatingProxyRatio = tinyCount / sorted.length;
    }
  }

  final isDiacriticShattered =
      leadingMarkFragments > 0 ||
      horizontalShatterBreaks >= 2 ||
      floatingProxyRatio >= 0.08;
  if (isDiacriticShattered) {
    return _ArabicExtractionMode.diacriticGeometry;
  }

  final isVisualLtr =
      visualLtrPairs > 0 && visualLtrPairs * 2 >= logicalRtlPairs;
  if (isVisualLtr) {
    return _ArabicExtractionMode.visualLtrStream;
  }

  return _ArabicExtractionMode.directLogical;
}

/// Preserves clean stream-order lines directly (used for English and clean
/// logical-order Arabic PDFs) while converting bounds to top-down coordinates
/// and preserving trailing `U+0002` soft-hyphens for `DocumentText`.
List<TextLine> _extractDirectStreamLines(
  double pageHeight,
  String text,
  List<PdfRect> rects,
) {
  final lines = <TextLine>[];

  final buf = StringBuffer();
  var top = double.infinity;
  var bottom = double.negativeInfinity;
  var left = double.infinity;
  var right = double.negativeInfinity;

  void flush() {
    final s = buf.toString().replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim();
    if (s.isNotEmpty && top.isFinite) {
      lines.add(
        TextLine(text: s, bounds: Rect.fromLTRB(left, top, right, bottom)),
      );
    }
    buf.clear();
    top = double.infinity;
    bottom = double.negativeInfinity;
    left = double.infinity;
    right = double.negativeInfinity;
  }

  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0D) continue;
    if (code == 0x0A) {
      flush();
      continue;
    }
    if (code == 0x0002) {
      final prevIsLatin = i > 0 && _isLatinOrDigit(text.codeUnitAt(i - 1));
      final nextIsLatin =
          i + 1 < text.length && _isLatinOrDigit(text.codeUnitAt(i + 1));
      if (prevIsLatin && nextIsLatin) {
        continue;
      }
      buf.write('-');
      continue;
    }
    if (code == 0xA0) {
      buf.write(' ');
      continue;
    }
    buf.writeCharCode(code);
    final r = rects[i];
    if (r.isNotEmpty && code != 0x20 && code != 0x09) {
      final t = pageHeight - r.top;
      final b = pageHeight - r.bottom;
      if (t < top) top = t;
      if (b > bottom) bottom = b;
      if (r.left < left) left = r.left;
      if (r.right > right) right = r.right;
    }
  }
  flush();
  return lines;
}

/// Reorders clean visual-LTR Arabic lines WITHOUT discarding explicit `0x20`
/// spaces and WITHOUT `centerX`-sorting overlapping Arabic glyphs.
List<TextLine> _extractVisualLtrStreamLines(
  double pageHeight,
  String text,
  List<PdfRect> rects,
) {
  final lines = <TextLine>[];
  var lineStart = 0;

  void processLine(int start, int end) {
    if (start >= end) return;

    var top = double.infinity;
    var bottom = double.negativeInfinity;
    var left = double.infinity;
    var right = double.negativeInfinity;
    final heights = <double>[];

    for (var i = start; i < end; i++) {
      final code = text.codeUnitAt(i);
      if (code == 0x0D || code == 0x20 || code == 0x09 || code == 0xA0) {
        continue;
      }
      final r = rects[i];
      if (r.isNotEmpty) {
        final t = pageHeight - r.top;
        final b = pageHeight - r.bottom;
        if (t < top) top = t;
        if (b > bottom) bottom = b;
        if (r.left < left) left = r.left;
        if (r.right > right) right = r.right;
        if (!_isTashkil(code) && b - t > 0) heights.add(b - t);
      }
    }
    if (!top.isFinite) return;

    heights.sort();
    final lineH = heights.isEmpty ? 12.0 : heights[(heights.length * 3) ~/ 4];

    // Group stream into grapheme clusters `[base, marks]` separated by explicit
    // whitespace OR unmistakable wide geometric gaps (> 0.55 * lineH).
    final tokens = <List<String>>[];
    var currentToken = <String>[];
    final pendingLeadingMarks = <int>[];
    double? prevRight;
    int? prevBaseCode;

    void flushToken() {
      if (currentToken.isNotEmpty) {
        tokens.add(currentToken);
        currentToken = <String>[];
      }
    }

    for (var i = start; i < end; i++) {
      final code = text.codeUnitAt(i);
      if (code == 0x0D || code == 0x0002) continue;
      if (code == 0x20 || code == 0x09 || code == 0xA0) {
        flushToken();
        prevRight = null;
        prevBaseCode = null;
        continue;
      }

      if (_isTashkil(code)) {
        if (currentToken.isNotEmpty) {
          currentToken[currentToken.length - 1] =
              '${currentToken.last}${String.fromCharCode(code)}';
        } else {
          pendingLeadingMarks.add(code);
        }
        continue;
      }

      final r = rects[i];
      if (prevRight != null && r.isNotEmpty && currentToken.isNotEmpty) {
        final gap = r.left - prevRight;
        final prevAr = prevBaseCode != null && _isArabicLetter(prevBaseCode);
        final nextAr = _isArabicLetter(code);
        final prevLat = prevBaseCode != null && _isLatinOrDigit(prevBaseCode);
        final nextLat = _isLatinOrDigit(code);
        final scriptChange = (prevAr && nextLat) || (prevLat && nextAr);
        if (scriptChange || gap > lineH * 0.55) {
          flushToken();
        }
      }

      var cluster = String.fromCharCode(code);
      if (pendingLeadingMarks.isNotEmpty) {
        cluster += String.fromCharCodes(pendingLeadingMarks);
        pendingLeadingMarks.clear();
      }
      currentToken.add(cluster);

      if (r.isNotEmpty) {
        prevRight = r.right;
      }
      prevBaseCode = code;
    }
    flushToken();
    if (tokens.isEmpty) return;

    bool tokIsArabic(List<String> tok) =>
        tok.any((cluster) => cluster.codeUnits.any(_isArabicLetter));
    bool tokIsLtr(List<String> tok) =>
        !tokIsArabic(tok) &&
        tok.any((cluster) => cluster.codeUnits.any(_isLatinOrDigit));

    var arabicChars = 0;
    var latinChars = 0;
    for (final tok in tokens) {
      for (final cluster in tok) {
        for (final unit in cluster.codeUnits) {
          if (_isArabicLetter(unit)) {
            arabicChars += 1;
          } else if (_isLatinOrDigit(unit)) {
            latinChars += 1;
          }
        }
      }
    }
    final isRtlLine = arabicChars > 0 && arabicChars >= latinChars;

    String renderTok(List<String> tok) {
      if (tokIsArabic(tok)) {
        final buf = StringBuffer();
        for (var i = tok.length - 1; i >= 0; i--) {
          final cluster = tok[i];
          buf.write(isRtlLine ? _mirrorRtlBrackets(cluster) : cluster);
        }
        return buf.toString();
      }
      final joined = tok.join();
      return isRtlLine ? _fixInvertedRtlBrackets(joined) : joined;
    }

    final ordered = <String>[];
    if (!isRtlLine) {
      var i = 0;
      while (i < tokens.length) {
        if (tokIsArabic(tokens[i])) {
          var j = i;
          while (j < tokens.length && tokIsArabic(tokens[j])) {
            j++;
          }
          for (var k = j - 1; k >= i; k--) {
            ordered.add(renderTok(tokens[k]));
          }
          i = j;
        } else {
          ordered.add(renderTok(tokens[i]));
          i++;
        }
      }
    } else {
      var i = tokens.length - 1;
      while (i >= 0) {
        if (tokIsLtr(tokens[i])) {
          var j = i;
          while (j >= 0 && tokIsLtr(tokens[j])) {
            j--;
          }
          for (var k = j + 1; k <= i; k++) {
            ordered.add(renderTok(tokens[k]));
          }
          i = j;
        } else {
          ordered.add(renderTok(tokens[i]));
          i--;
        }
      }
    }

    final lineText = ordered.join(' ').trim();
    if (lineText.isNotEmpty) {
      lines.add(
        TextLine(
          text: lineText,
          bounds: Rect.fromLTRB(left, top, right, bottom),
        ),
      );
    }
  }

  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      processLine(lineStart, i);
      lineStart = i + 1;
    }
  }
  processLine(lineStart, text.length);
  return lines;
}

class _Glyph {
  _Glyph({
    required this.codeUnit,
    required this.streamIndex,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
  });

  final int codeUnit;
  final int streamIndex;
  final double left;
  final double right;
  final double top;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get width => right - left;
  double get height => bottom - top;
  bool get isMark => _isTashkil(codeUnit);
}

class _SpaceMarker {
  const _SpaceMarker({
    required this.streamIndex,
    required this.x,
    required this.y,
  });

  final int streamIndex;
  final double x;
  final double y;
}

class _Cluster {
  _Cluster(this.base, {required this.isFloatingProxy})
    : left = base.left,
      right = base.right,
      top = base.top,
      bottom = base.bottom;

  final _Glyph base;
  final bool isFloatingProxy;
  final List<_Glyph> marks = <_Glyph>[];
  double left;
  double right;
  final double top;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get width => right - left;

  void addMark(_Glyph m) {
    marks.add(m);
    if (m.left < left) left = m.left;
    if (m.right > right) right = m.right;
  }

  bool hasWordFinalTanwinBefore(int nextCode) {
    for (final m in marks) {
      if (m.codeUnit == 0x064C || m.codeUnit == 0x064D) {
        // Dammatan (ٌ) and Kasratan (ٍ) are strictly word-final.
        return true;
      }
      if (m.codeUnit == 0x064B && nextCode != 0x0627 && nextCode != 0x0649) {
        // Fathatan (ً) is word-final unless followed by silent ا or ى.
        return true;
      }
    }
    return false;
  }

  String get text {
    if (marks.isEmpty) return String.fromCharCode(base.codeUnit);
    final sortedMarks = List<_Glyph>.of(marks)
      ..sort((a, b) {
        final aShadda = a.codeUnit == 0x0651 ? 0 : 1;
        final bShadda = b.codeUnit == 0x0651 ? 0 : 1;
        if (aShadda != bShadda) return aShadda.compareTo(bShadda);
        return a.streamIndex.compareTo(b.streamIndex);
      });
    final buf = StringBuffer()..writeCharCode(base.codeUnit);
    for (final m in sortedMarks) {
      buf.writeCharCode(m.codeUnit);
    }
    return buf.toString();
  }
}

double _estimatedFloatingArabicWidth(int code, double lineH) {
  // Wide 3-tooth / bowl letters (س ش ص ض).
  if (code == 0x0633 || code == 0x0634 || code == 0x0635 || code == 0x0636) {
    return lineH * 0.92;
  }
  // Narrow letters (ا أ إ آ ٱ ل ر ز د ذ و ة).
  if (code == 0x0627 ||
      code == 0x0623 ||
      code == 0x0625 ||
      code == 0x0622 ||
      code == 0x0671 ||
      code == 0x0644 ||
      code == 0x0631 ||
      code == 0x0632 ||
      code == 0x062F ||
      code == 0x0630 ||
      code == 0x0648 ||
      code == 0x0629) {
    return lineH * 0.42;
  }
  return lineH * 0.62;
}

List<TextLine> _reconstructArabicGeometryLines(
  double pageHeight,
  String text,
  List<PdfRect> rects,
) {
  final allGlyphs = <_Glyph>[];
  final allSpaces = <_SpaceMarker>[];

  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    final r = rects[i];
    if (code == 0x20 || code == 0xA0) {
      allSpaces.add(
        _SpaceMarker(streamIndex: i, x: r.left, y: pageHeight - r.bottom),
      );
      continue;
    }
    if (code == 0x0A || code == 0x0D || code == 0x09 || code == 0x0002) {
      continue;
    }
    if (r.isEmpty) continue;
    allGlyphs.add(
      _Glyph(
        codeUnit: code,
        streamIndex: i,
        left: r.left,
        right: r.right,
        top: pageHeight - r.top,
        bottom: pageHeight - r.bottom,
      ),
    );
  }
  if (allGlyphs.isEmpty) return const <TextLine>[];

  final tallHeights =
      allGlyphs
          .where((g) => !g.isMark && g.height >= 7.0)
          .map((g) => g.height)
          .toList()
        ..sort();
  final pageCapHeight = tallHeights.isEmpty
      ? 14.0
      : tallHeights[(tallHeights.length * 3) ~/ 4];

  final chunks = _splitColumnChunks(allGlyphs, pageCapHeight);
  final result = <TextLine>[];

  for (final chunk in chunks) {
    // 1) Cluster main-body glyphs strictly by vertical overlap so tightly
    //    spaced consecutive lines never merge together.
    final mainThreshold = pageCapHeight * 0.44;
    final mainGlyphs =
        chunk.where((g) => !g.isMark && g.height >= mainThreshold).toList()
          ..sort((a, b) => a.top.compareTo(b.top));

    if (mainGlyphs.isEmpty) {
      continue;
    }

    final bands = <List<_Glyph>>[];
    final bandTops = <double>[];
    final bandBots = <double>[];
    for (final g in mainGlyphs) {
      if (bands.isEmpty) {
        bands.add(<_Glyph>[g]);
        bandTops.add(g.top);
        bandBots.add(g.bottom);
      } else {
        final last = bands.length - 1;
        if (g.top < bandBots[last] - 1.0) {
          bands[last].add(g);
          if (g.top < bandTops[last]) bandTops[last] = g.top;
          if (g.bottom > bandBots[last]) bandBots[last] = g.bottom;
        } else {
          bands.add(<_Glyph>[g]);
          bandTops.add(g.top);
          bandBots.add(g.bottom);
        }
      }
    }

    // 2) Attach floating diacritic-proxy glyphs and combining marks to the
    //    vertically closest main-body line band.
    for (final g in chunk) {
      if (!g.isMark && g.height >= mainThreshold) continue;
      final cy = (g.top + g.bottom) / 2;
      var bestIdx = 0;
      var bestDist = double.infinity;
      for (var bi = 0; bi < bands.length; bi++) {
        final dist = cy < bandTops[bi]
            ? (bandTops[bi] - cy)
            : (cy > bandBots[bi] ? (cy - bandBots[bi]) : 0.0);
        if (dist < bestDist) {
          bestDist = dist;
          bestIdx = bi;
        }
      }
      bands[bestIdx].add(g);
    }

    for (var bi = 0; bi < bands.length; bi++) {
      final bandGlyphs = bands[bi];
      final baseGlyphs = bandGlyphs.where((g) => !g.isMark).toList();
      final markGlyphs = bandGlyphs.where((g) => g.isMark).toList();
      if (baseGlyphs.isEmpty) continue;

      final bandLeft = bandGlyphs.map((g) => g.left).reduce(math.min);
      final bandRight = bandGlyphs.map((g) => g.right).reduce(math.max);
      final bandTop = bandTops[bi];
      final bandBot = bandBots[bi];

      final bandHasArabic = baseGlyphs.any((g) => _isArabicLetter(g.codeUnit));
      if (!bandHasArabic) {
        final minIdx = bandGlyphs.map((g) => g.streamIndex).reduce(math.min);
        final maxIdx = bandGlyphs.map((g) => g.streamIndex).reduce(math.max);
        var lineText = text
            .substring(minIdx, maxIdx + 1)
            .replaceAll('\u0002', '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        // Restore mirrored visual-LTR neutral RTL lines like ")42( / 2026-12-15".
        if (RegExp(r'\)\d+\(').hasMatch(lineText)) {
          lineText = lineText
              .split(' ')
              .reversed
              .map(_mirrorRtlBrackets)
              .join(' ');
        }
        if (lineText.isNotEmpty) {
          result.add(
            TextLine(
              text: lineText,
              bounds: Rect.fromLTRB(bandLeft, bandTop, bandRight, bandBot),
            ),
          );
        }
        continue;
      }

      // 3) Per-line scale: 75th percentile of main glyphs on this line floored
      //    by 82% of the line's tallest glyph so lines without Alef/Lam keep a
      //    stable font scale.
      final lineMainHs =
          baseGlyphs
              .where((g) => g.height >= mainThreshold)
              .map((g) => g.height)
              .toList()
            ..sort();
      final rawLineH = lineMainHs.isEmpty
          ? pageCapHeight
          : lineMainHs[(lineMainHs.length * 3) ~/ 4];
      final maxLineH = lineMainHs.isEmpty ? pageCapHeight : lineMainHs.last;
      final lineH = math.max(rawLineH, maxLineH * 0.82);

      // Determine the dominant baseline Y for this line band.
      final bottomBuckets = <int, int>{};
      for (final g in baseGlyphs) {
        if (g.height >= lineH * 0.45) {
          final bucket = (g.bottom * 2).round();
          bottomBuckets[bucket] = (bottomBuckets[bucket] ?? 0) + 1;
        }
      }
      var baselineY = bandBot;
      var bestBucketCount = -1;
      for (final entry in bottomBuckets.entries) {
        if (entry.value > bestBucketCount) {
          bestBucketCount = entry.value;
          baselineY = entry.key / 2.0;
        }
      }

      final bandBaselineSpaceXs = <double>[];
      for (final sp in allSpaces) {
        if ((sp.y - baselineY).abs() <= 0.6 &&
            sp.x >= bandLeft - 4.0 &&
            sp.x <= bandRight + 4.0) {
          final insideBase = baseGlyphs.any(
            (g) =>
                g.height >= lineH * 0.45 &&
                sp.x > g.left + 0.5 &&
                sp.x < g.right - 0.5,
          );
          if (!insideBase) {
            bandBaselineSpaceXs.add(sp.x);
          }
        }
      }

      // 4) Reunite PDFium-split `[base + marks]` boxes using exact `(top, bottom)`
      //    sibling matching first so diacritics never jump onto adjacent letters.
      final clusters = baseGlyphs
          .map((g) => _Cluster(g, isFloatingProxy: g.height < lineH * 0.42))
          .toList();
      for (final m in markGlyphs) {
        _Cluster? match;
        var bestScore = double.infinity;

        for (final c in clusters) {
          if (!_isArabicLetter(c.base.codeUnit)) continue;
          if ((m.top - c.top).abs() < 0.05 &&
              (m.bottom - c.bottom).abs() < 0.05) {
            final dx = (m.centerX - c.centerX).abs();
            final streamDist = (m.streamIndex - c.base.streamIndex).abs();
            final score = dx + (streamDist <= 3 ? 0.0 : 2.0);
            if (score < bestScore) {
              bestScore = score;
              match = c;
            }
          }
        }
        if (match == null) {
          for (final c in clusters) {
            if (!_isArabicLetter(c.base.codeUnit)) continue;
            final dx = (m.centerX - c.centerX).abs();
            if (dx < bestScore) {
              bestScore = dx;
              match = c;
            }
          }
        }
        match?.addMark(m);
      }

      final arabicCount = clusters
          .where((c) => _isArabicLetter(c.base.codeUnit))
          .length;
      final latinCount = clusters
          .where((c) => _isLatinOrDigit(c.base.codeUnit))
          .length;
      final isRtlLine = arabicCount > 0 && arabicCount >= latinCount;

      final lineText = _orderArabicOrMixedBand(
        clusters,
        isRtlLine: isRtlLine,
        lineH: lineH,
        baselineSpaceXs: bandBaselineSpaceXs,
      );
      if (lineText.isNotEmpty) {
        result.add(
          TextLine(
            text: lineText,
            bounds: Rect.fromLTRB(bandLeft, bandTop, bandRight, bandBot),
          ),
        );
      }
    }
  }

  return result;
}

List<List<_Glyph>> _splitColumnChunks(
  List<_Glyph> glyphs,
  double pageCapHeight,
) {
  final chunks = <List<_Glyph>>[];
  var current = <_Glyph>[];
  double? prevBottom;
  for (final g in glyphs) {
    if (current.isNotEmpty && prevBottom != null) {
      if (g.top < prevBottom - pageCapHeight * 4.0) {
        final lastBase = current.lastWhere(
          (x) => !x.isMark,
          orElse: () => current.last,
        );
        if ((g.left - lastBase.right).abs() > pageCapHeight * 3.0) {
          chunks.add(current);
          current = <_Glyph>[];
          prevBottom = null;
        }
      }
    }
    current.add(g);
    if (!g.isMark) {
      prevBottom = prevBottom == null
          ? g.bottom
          : math.max(prevBottom, g.bottom);
    }
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}

String _orderArabicOrMixedBand(
  List<_Cluster> clusters, {
  required bool isRtlLine,
  required double lineH,
  required List<double> baselineSpaceXs,
}) {
  final visual = List<_Cluster>.of(clusters)
    ..sort((a, b) => a.centerX.compareTo(b.centerX));

  double effectiveLeft(_Cluster c) {
    if (c.isFloatingProxy && _isArabicLetter(c.base.codeUnit)) {
      final estW = _estimatedFloatingArabicWidth(c.base.codeUnit, lineH);
      if (c.width < estW) {
        return c.centerX - estW / 2;
      }
    }
    return c.left;
  }

  double effectiveRight(_Cluster c) {
    if (c.isFloatingProxy && _isArabicLetter(c.base.codeUnit)) {
      final estW = _estimatedFloatingArabicWidth(c.base.codeUnit, lineH);
      if (c.width < estW) {
        return c.centerX + estW / 2;
      }
    }
    return c.right;
  }

  final tokens = <List<_Cluster>>[];
  var current = <_Cluster>[visual.first];

  for (var i = 1; i < visual.length; i++) {
    final prev = visual[i - 1]; // visually left
    final next = visual[i]; // visually right

    final prevAr = _isArabicLetter(prev.base.codeUnit);
    final nextAr = _isArabicLetter(next.base.codeUnit);
    final prevLat = _isLatinOrDigit(prev.base.codeUnit);
    final nextLat = _isLatinOrDigit(next.base.codeUnit);
    final prevDigit = _isDigit(prev.base.codeUnit);
    final nextDigit = _isDigit(next.base.codeUnit);

    final scriptChange = (prevAr && nextLat) || (prevLat && nextAr);
    final rawGap = next.left - prev.right;
    final adjGap = effectiveLeft(next) - effectiveRight(prev);
    final hasBaselineSpaceBetween = baselineSpaceXs.any(
      (sx) => sx >= prev.right - 1.5 && sx <= next.left + 1.5,
    );

    bool isBreak;
    if (scriptChange) {
      isBreak = true;
    } else if (_isAttachPunct(prev.base.codeUnit) ||
        _isAttachPunct(next.base.codeUnit)) {
      final isNumericPunct =
          (prev.base.codeUnit == 0x2E ||
              next.base.codeUnit == 0x2E ||
              prev.base.codeUnit == 0x2D ||
              next.base.codeUnit == 0x2D) &&
          (prevDigit || nextDigit);
      if (isNumericPunct) {
        isBreak = rawGap > lineH * 0.55;
      } else if (isRtlLine && _isAttachPunct(next.base.codeUnit) && prevAr) {
        // Punctuation ends the preceding RTL word (visually on the right).
        isBreak = rawGap > lineH * 0.18;
      } else if (!isRtlLine && _isAttachPunct(prev.base.codeUnit) && nextLat) {
        // Sentence punctuation ends the preceding LTR word (e.g. "changes. The").
        isBreak = rawGap > lineH * 0.20;
      } else {
        isBreak = rawGap > lineH * 0.40;
      }
    } else if (prevAr && nextAr) {
      // In RTL reading order, `next` (visually right) precedes `prev` (left).
      final forcedWordBoundary =
          _isWordFinalOnlyArabicBase(next.base.codeUnit) ||
          next.hasWordFinalTanwinBefore(prev.base.codeUnit);
      if (forcedWordBoundary) {
        isBreak = true;
      } else if (!prev.isFloatingProxy && !next.isFloatingProxy) {
        isBreak = rawGap > lineH * 0.34;
      } else if (hasBaselineSpaceBetween && rawGap > lineH * 0.25) {
        isBreak = true;
      } else {
        isBreak = adjGap > lineH * 0.42;
      }
    } else {
      isBreak = rawGap > lineH * 0.28;
    }

    if (isBreak) {
      tokens.add(current);
      current = <_Cluster>[next];
    } else {
      current.add(next);
    }
  }
  tokens.add(current);

  bool tokenIsArabic(List<_Cluster> tok) =>
      tok.any((c) => _isArabicLetter(c.base.codeUnit));
  bool tokenIsLtr(List<_Cluster> tok) =>
      !tokenIsArabic(tok) && tok.any((c) => _isLatinOrDigit(c.base.codeUnit));

  String renderToken(List<_Cluster> tok) {
    if (tokenIsArabic(tok)) {
      final buf = StringBuffer();
      for (var i = tok.length - 1; i >= 0; i--) {
        buf.write(tok[i].text);
      }
      return buf.toString();
    }
    final buf = StringBuffer();
    for (final c in tok) {
      buf.write(c.text);
    }
    final s = buf.toString();
    return isRtlLine ? _fixInvertedRtlBrackets(s) : s;
  }

  if (!isRtlLine) {
    final out = <String>[];
    var i = 0;
    while (i < tokens.length) {
      if (tokenIsArabic(tokens[i])) {
        var j = i;
        while (j < tokens.length && tokenIsArabic(tokens[j])) {
          j++;
        }
        for (var k = j - 1; k >= i; k--) {
          out.add(renderToken(tokens[k]));
        }
        i = j;
      } else {
        out.add(renderToken(tokens[i]));
        i++;
      }
    }
    return out.join(' ');
  }

  final out = <String>[];
  var i = tokens.length - 1;
  while (i >= 0) {
    if (tokenIsLtr(tokens[i])) {
      var j = i;
      while (j >= 0 && tokenIsLtr(tokens[j])) {
        j--;
      }
      for (var k = j + 1; k <= i; k++) {
        out.add(renderToken(tokens[k]));
      }
      i = j;
    } else {
      out.add(renderToken(tokens[i]));
      i--;
    }
  }
  return out.join(' ');
}
