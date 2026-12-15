import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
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
    return _extractLinesFromRaw(page, raw);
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
    final lines = _extractLinesFromRaw(page, raw);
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

bool _isTashkil(int c) => (c >= 0x064B && c <= 0x065F) || c == 0x0670;

bool _isArabicLetter(int c) =>
    (c >= 0x0620 && c <= 0x064A) ||
    (c >= 0x066E && c <= 0x06D5) ||
    (c >= 0x0750 && c <= 0x077F) ||
    (c >= 0x08A0 && c <= 0x08FF) ||
    (c >= 0xFB50 && c <= 0xFDFF) ||
    (c >= 0xFE70 && c <= 0xFEFF);

bool _isLatinOrDigit(int c) =>
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    (c >= 0x30 && c <= 0x39);

List<TextLine> _extractLinesFromRaw(PdfPage page, PdfPageRawText raw) {
  final text = raw.fullText;
  final rects = raw.charRects;
  if (text.isEmpty || text.length != rects.length) {
    return const <TextLine>[];
  }

  final hasArabic = text.codeUnits.any(_isArabicLetter);
  if (!hasArabic || !_needsArabicGeometryReconstruction(text, rects)) {
    return _extractDirectStreamLines(page, raw);
  }
  return _reconstructArabicGeometryLines(page, raw);
}

/// Detects whether an Arabic page is stored in visual-LTR order or shattered
/// across fake `\r\n` breaks at diacritics (e.g., Chromium/Skia PDFs where
/// PDFium ignores `/ActualText`), versus clean logical-order Arabic streams
/// where consecutive Arabic letters step right-to-left cleanly.
bool _needsArabicGeometryReconstruction(String text, List<PdfRect> rects) {
  var visualLtrPairs = 0;
  var logicalRtlPairs = 0;
  var leadingMarkFragments = 0;

  var startOfLine = true;
  int? prevArabicIdx;
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0A || code == 0x0D) {
      startOfLine = true;
      prevArabicIdx = null;
      continue;
    }
    if (code == 0x20 || code == 0x09) {
      prevArabicIdx = null;
      continue;
    }
    if (startOfLine && _isTashkil(code)) {
      leadingMarkFragments += 1;
    }
    startOfLine = false;

    if (_isArabicLetter(code) && rects[i].isNotEmpty) {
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

  // Trigger geometry reconstruction if combining marks start lines (diacritic
  // line-shattering) or a meaningful share of Arabic pairs advance left-to-right.
  if (leadingMarkFragments > 0) return true;
  if (visualLtrPairs > 0 && visualLtrPairs * 3 >= logicalRtlPairs) return true;

  // Also check if consecutive newline-separated fragments overlap heavily in Y
  // (indicative of PDFium breaking a single Arabic line at Td mark jumps).
  var sameYBreaks = 0;
  double? prevLineTop;
  double? prevLineBot;
  var curTop = double.infinity;
  var curBot = double.negativeInfinity;
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0A) {
      if (curTop.isFinite) {
        if (prevLineTop != null && prevLineBot != null) {
          final overlap =
              math.min(prevLineBot, curBot) - math.max(prevLineTop, curTop);
          if (overlap > -4.0) {
            sameYBreaks += 1;
          }
        }
        prevLineTop = curTop;
        prevLineBot = curBot;
      }
      curTop = double.infinity;
      curBot = double.negativeInfinity;
      continue;
    }
    if (code == 0x0D || code == 0x20 || code == 0x09) continue;
    final r = rects[i];
    if (r.isNotEmpty) {
      if (r.bottom < curTop) curTop = r.bottom;
      if (r.top > curBot) curBot = r.top;
    }
  }
  return sameYBreaks >= 2;
}

/// Preserves clean stream-order lines directly (used for English and clean
/// logical-order Arabic PDFs) while converting bounds to top-down coordinates
/// and preserving trailing `U+0002` soft-hyphens for `DocumentText`.
List<TextLine> _extractDirectStreamLines(PdfPage page, PdfPageRawText raw) {
  final text = raw.fullText;
  final rects = raw.charRects;
  final lines = <TextLine>[];

  final buf = StringBuffer();
  var top = double.infinity;
  var bottom = double.negativeInfinity;
  var left = double.infinity;
  var right = double.negativeInfinity;

  void flush() {
    final s = buf.toString().replaceAll(RegExp(r'[ \t]+'), ' ').trim();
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
    buf.writeCharCode(code);
    final r = rects[i];
    if (r.isNotEmpty && code != 0x20 && code != 0x09) {
      final t = page.height - r.top;
      final b = page.height - r.bottom;
      if (t < top) top = t;
      if (b > bottom) bottom = b;
      if (r.left < left) left = r.left;
      if (r.right > right) right = r.right;
    }
  }
  flush();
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
  double get height => bottom - top;
  bool get isMark => _isTashkil(codeUnit);
}

class _Cluster {
  _Cluster(this.base) : left = base.left, right = base.right;

  final _Glyph base;
  final List<_Glyph> marks = <_Glyph>[];
  double left;
  double right;

  double get centerX => (left + right) / 2;

  void addMark(_Glyph m) {
    marks.add(m);
    if (m.left < left) left = m.left;
    if (m.right > right) right = m.right;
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

class _LineBand {
  _LineBand(this.glyphs, this.top, this.bottom, this.left, this.right);

  final List<_Glyph> glyphs;
  double top;
  double bottom;
  double left;
  double right;

  void merge(_LineBand other) {
    glyphs.addAll(other.glyphs);
    if (other.top < top) top = other.top;
    if (other.bottom > bottom) bottom = other.bottom;
    if (other.left < left) left = other.left;
    if (other.right > right) right = other.right;
  }
}

List<TextLine> _reconstructArabicGeometryLines(
  PdfPage page,
  PdfPageRawText raw,
) {
  final text = raw.fullText;
  final rects = raw.charRects;

  final allGlyphs = <_Glyph>[];
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0A ||
        code == 0x0D ||
        code == 0x20 ||
        code == 0x09 ||
        code == 0xA0 ||
        code == 0x0002) {
      continue;
    }
    final r = rects[i];
    if (r.isEmpty) continue;
    allGlyphs.add(
      _Glyph(
        codeUnit: code,
        streamIndex: i,
        left: r.left,
        right: r.right,
        top: page.height - r.top,
        bottom: page.height - r.bottom,
      ),
    );
  }
  if (allGlyphs.isEmpty) return const <TextLine>[];

  final tallHeights =
      allGlyphs
          .where((g) => !g.isMark && g.height >= 8.0)
          .map((g) => g.height)
          .toList()
        ..sort();
  final medianHeight = tallHeights.isEmpty
      ? 14.0
      : tallHeights[tallHeights.length ~/ 2];

  final chunks = _splitColumnChunks(allGlyphs, medianHeight);
  final result = <TextLine>[];

  for (final chunk in chunks) {
    final sortedByTop = List<_Glyph>.of(chunk)
      ..sort((a, b) => a.top.compareTo(b.top));
    final bands = <_LineBand>[];
    final mergeGapTol = medianHeight * 0.45;

    for (final g in sortedByTop) {
      final band = _LineBand([g], g.top, g.bottom, g.left, g.right);
      if (bands.isEmpty) {
        bands.add(band);
      } else {
        final last = bands.last;
        if (band.top - last.bottom <= mergeGapTol) {
          last.merge(band);
        } else {
          bands.add(band);
        }
      }
    }

    for (final band in bands) {
      final baseGlyphs = band.glyphs.where((g) => !g.isMark).toList();
      final markGlyphs = band.glyphs.where((g) => g.isMark).toList();
      if (baseGlyphs.isEmpty) continue;

      final bandHasArabic = baseGlyphs.any((g) => _isArabicLetter(g.codeUnit));
      if (!bandHasArabic) {
        final minIdx = band.glyphs.map((g) => g.streamIndex).reduce(math.min);
        final maxIdx = band.glyphs.map((g) => g.streamIndex).reduce(math.max);
        final lineText = text
            .substring(minIdx, maxIdx + 1)
            .replaceAll('\u0002', '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (lineText.isNotEmpty) {
          result.add(
            TextLine(
              text: lineText,
              bounds: Rect.fromLTRB(
                band.left,
                band.top,
                band.right,
                band.bottom,
              ),
            ),
          );
        }
        continue;
      }

      final clusters = baseGlyphs.map(_Cluster.new).toList();
      for (final m in markGlyphs) {
        _Cluster? nearest;
        var bestScore = double.infinity;
        for (final c in clusters) {
          if (!_isArabicLetter(c.base.codeUnit)) continue;
          final dx = (m.centerX - c.base.centerX).abs();
          final sameBoxY =
              (m.top - c.base.top).abs() < 0.2 &&
              (m.bottom - c.base.bottom).abs() < 0.2;
          final streamDist = (m.streamIndex - c.base.streamIndex).abs();
          final score =
              dx + (sameBoxY ? 0.0 : 20.0) + (streamDist <= 2 ? 0.0 : 4.0);
          if (score < bestScore) {
            bestScore = score;
            nearest = c;
          }
        }
        nearest?.addMark(m);
      }

      final arabicCount = clusters
          .where((c) => _isArabicLetter(c.base.codeUnit))
          .length;
      final latinCount = clusters
          .where((c) => _isLatinOrDigit(c.base.codeUnit))
          .length;
      final isRtlLine = arabicCount >= latinCount;

      final lineText = _orderArabicOrMixedBand(
        clusters,
        isRtlLine: isRtlLine,
        bodyHeight: medianHeight,
      );
      if (lineText.isNotEmpty) {
        result.add(
          TextLine(
            text: lineText,
            bounds: Rect.fromLTRB(band.left, band.top, band.right, band.bottom),
          ),
        );
      }
    }
  }

  return result;
}

List<List<_Glyph>> _splitColumnChunks(
  List<_Glyph> glyphs,
  double medianHeight,
) {
  final chunks = <List<_Glyph>>[];
  var current = <_Glyph>[];
  double? prevBottom;
  for (final g in glyphs) {
    if (current.isNotEmpty && prevBottom != null) {
      if (g.top < prevBottom - medianHeight * 4.0) {
        final lastBase = current.lastWhere(
          (x) => !x.isMark,
          orElse: () => current.last,
        );
        if ((g.left - lastBase.right).abs() > medianHeight * 3.0) {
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
  required double bodyHeight,
}) {
  final visual = List<_Cluster>.of(clusters)
    ..sort((a, b) => a.centerX.compareTo(b.centerX));

  final tokens = <List<_Cluster>>[];
  var current = <_Cluster>[visual.first];

  double effectiveLeft(_Cluster c) {
    if (_isArabicLetter(c.base.codeUnit) && c.base.height < bodyHeight * 0.65) {
      return c.left - bodyHeight * 0.22;
    }
    return c.left;
  }

  double effectiveRight(_Cluster c) {
    if (_isArabicLetter(c.base.codeUnit) && c.base.height < bodyHeight * 0.65) {
      return c.right + bodyHeight * 0.22;
    }
    return c.right;
  }

  final arabicGapThreshold = bodyHeight * 0.28;
  final latinGapThreshold = bodyHeight * 0.24;

  for (var i = 1; i < visual.length; i++) {
    final prev = visual[i - 1];
    final next = visual[i];
    final gap = effectiveLeft(next) - effectiveRight(prev);

    final prevAr = _isArabicLetter(prev.base.codeUnit);
    final nextAr = _isArabicLetter(next.base.codeUnit);
    final prevLat = _isLatinOrDigit(prev.base.codeUnit);
    final nextLat = _isLatinOrDigit(next.base.codeUnit);

    final scriptChange = (prevAr && nextLat) || (prevLat && nextAr);
    final threshold = (prevAr || nextAr)
        ? arabicGapThreshold
        : latinGapThreshold;

    if (scriptChange || gap > threshold) {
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
    return buf.toString();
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
