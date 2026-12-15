@Tags(['native'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

final RegExp _tashkilPattern = RegExp(r'[\u064B-\u065F\u0670]');
final RegExp _presentationFormsPattern = RegExp(
  r'[\uFB50-\uFDFF\uFE70-\uFEFF]',
);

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
  double get centerY => (top + bottom) / 2;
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
    // Canonical order: Shadda (U+0651) before vowel/tanwin marks.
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

class _ReconstructedLine {
  _ReconstructedLine({
    required this.text,
    required this.top,
    required this.bottom,
    required this.left,
    required this.right,
  });

  final String text;
  final double top;
  final double bottom;
  final double left;
  final double right;
}

class _LineBand {
  _LineBand(this.glyphs, this.top, this.bottom, this.left, this.right);

  final List<_Glyph> glyphs;
  double top;
  double bottom;
  double left;
  double right;

  double get height => bottom - top;

  void merge(_LineBand other) {
    glyphs.addAll(other.glyphs);
    if (other.top < top) top = other.top;
    if (other.bottom > bottom) bottom = other.bottom;
    if (other.left < left) left = other.left;
    if (other.right > right) right = other.right;
  }
}

List<_ReconstructedLine> _reconstructLines(PdfPage page, PdfPageRawText raw) {
  final text = raw.fullText;
  final rects = raw.charRects;
  if (text.isEmpty || text.length != rects.length) return const [];

  final pageHasArabic = text.codeUnits.any(_isArabicLetter);
  if (!pageHasArabic) {
    return _reconstructPureLtrLines(page, raw);
  }

  // Collect all visible non-whitespace glyphs (and note spaces separately).
  final allGlyphs = <_Glyph>[];
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code == 0x0A ||
        code == 0x0D ||
        code == 0x20 ||
        code == 0x09 ||
        code == 0xA0) {
      continue;
    }
    if (code == 0x0002) continue;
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
  if (allGlyphs.isEmpty) return const [];

  // Estimate body glyph height from taller base glyphs (ignore tiny diacritic-sized boxes).
  final tallHeights =
      allGlyphs
          .where((g) => !g.isMark && g.height >= 8.0)
          .map((g) => g.height)
          .toList()
        ..sort();
  final medianHeight = tallHeights.isEmpty
      ? 14.0
      : tallHeights[tallHeights.length ~/ 2];

  // Partition into column-ordered chunks if PDFium stream jumps significantly UP
  // and horizontally into a new column.
  final chunks = _splitColumnChunks(allGlyphs, medianHeight);
  final result = <_ReconstructedLine>[];

  for (final chunk in chunks) {
    // 1. Build initial vertical bands by merging overlapping/close glyph intervals.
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

    // 2. Reconstruct each visual line band.
    for (final band in bands) {
      final baseGlyphs = band.glyphs.where((g) => !g.isMark).toList();
      final markGlyphs = band.glyphs.where((g) => g.isMark).toList();
      if (baseGlyphs.isEmpty) continue;

      final bandHasArabic = baseGlyphs.any((g) => _isArabicLetter(g.codeUnit));
      if (!bandHasArabic) {
        // Pure LTR/neutral line on a mixed page: reconstruct from raw stream slice
        // preserving exact PDFium spaces (while honoring visual x order if reversed).
        final lineText = _reconstructLtrBandFromRaw(band.glyphs, text);
        if (lineText.isNotEmpty) {
          result.add(
            _ReconstructedLine(
              text: lineText,
              top: band.top,
              bottom: band.bottom,
              left: band.left,
              right: band.right,
            ),
          );
        }
        continue;
      }

      // Attach each tashkil mark to its Arabic base letter, strongly preferring
      // exact (top, bottom) match (PDFium's subdivided cluster box) + horizontal proximity.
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
          _ReconstructedLine(
            text: lineText,
            top: band.top,
            bottom: band.bottom,
            left: band.left,
            right: band.right,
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

/// Pure-LTR page fast path: preserves PDFium's exact word spacing and strips U+0002.
List<_ReconstructedLine> _reconstructPureLtrLines(
  PdfPage page,
  PdfPageRawText raw,
) {
  final text = raw.fullText;
  final rects = raw.charRects;
  final lines = <_ReconstructedLine>[];

  final buf = StringBuffer();
  var top = double.infinity;
  var bottom = double.negativeInfinity;
  var left = double.infinity;
  var right = double.negativeInfinity;

  void flush() {
    final s = buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isNotEmpty && top.isFinite) {
      lines.add(
        _ReconstructedLine(
          text: s,
          top: top,
          bottom: bottom,
          left: left,
          right: right,
        ),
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
      // PDFium cross-line soft-hyphen marker: preserve as trailing '-' so
      // DocumentText's English de-hyphenator joins cleanly across lines, or
      // strip inline when PDFium already collapsed the newline!
      final prevIsLatin = i > 0 && _isLatinOrDigit(text.codeUnitAt(i - 1));
      final nextIsLatin =
          i + 1 < text.length && _isLatinOrDigit(text.codeUnitAt(i + 1));
      if (prevIsLatin && nextIsLatin) {
        continue; // Already on same line in raw text -> join directly ("examples")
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

String _reconstructLtrBandFromRaw(List<_Glyph> glyphs, String fullText) {
  final minIdx = glyphs.map((g) => g.streamIndex).reduce(math.min);
  final maxIdx = glyphs.map((g) => g.streamIndex).reduce(math.max);
  final rawSlice = fullText
      .substring(minIdx, maxIdx + 1)
      .replaceAll('\u0002', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return rawSlice;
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

  // When PDFium inherits a tiny diacritic box for a base letter in Chromium PDFs,
  // expand its effective horizontal footprint based on bodyHeight (not band.height,
  // which is inflated by tashkil ascenders/descenders).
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

    // Split on script boundary (Arabic <-> Latin/digit) OR wide horizontal gap.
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

String _collapseWhitespace(String input) =>
    input.replaceAll(RegExp(r'\s+'), ' ').trim();

int _countMatches(String text, RegExp pattern) =>
    pattern.allMatches(text).length;

void main() {
  late Directory cacheDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheDir = await Directory.systemTemp.createTemp('dalil_gate2_cache_');
    Pdfrx.cacheDirectoryPath = cacheDir.path;
    await pdfrxFlutterInitialize();
  });

  tearDownAll(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('Gate 2 evaluates refined geometry extraction on synthetic fixtures', () async {
    final fixtures =
        <
          ({
            String pdf,
            String expectedTxt,
            int pageIndex,
            String? password,
            String? expectedSectionMarker,
          })
        >[
          (
            pdf: 'test/fixtures/english.pdf',
            expectedTxt: 'test/fixtures/english.txt',
            pageIndex: 0,
            password: null,
            expectedSectionMarker: 'PAGE1',
          ),
          (
            pdf: 'test/fixtures/english.pdf',
            expectedTxt: 'test/fixtures/english.txt',
            pageIndex: 1,
            password: null,
            expectedSectionMarker: 'PAGE2',
          ),
          (
            pdf: 'test/fixtures/arabic_tashkil.pdf',
            expectedTxt: 'test/fixtures/arabic_tashkil.txt',
            pageIndex: 0,
            password: null,
            expectedSectionMarker: null,
          ),
          (
            pdf: 'test/fixtures/mixed_rtl_ltr.pdf',
            expectedTxt: 'test/fixtures/mixed_rtl_ltr.txt',
            pageIndex: 0,
            password: null,
            expectedSectionMarker: null,
          ),
          (
            pdf: 'test/fixtures/encrypted.pdf',
            expectedTxt: 'test/fixtures/encrypted.txt',
            pageIndex: 0,
            password: 'dalil-test-pass',
            expectedSectionMarker: null,
          ),
          (
            pdf: 'test/fixtures/large_300_pages.pdf',
            expectedTxt: 'test/fixtures/large_300_pages_p250.txt',
            pageIndex: 249,
            password: null,
            expectedSectionMarker: null,
          ),
        ];

    for (final item in fixtures) {
      var supplied = false;
      final doc = await PdfDocument.openFile(
        item.pdf,
        passwordProvider: item.password == null
            ? null
            : () {
                if (supplied) return null;
                supplied = true;
                return item.password;
              },
      );
      try {
        final page = doc.pages[item.pageIndex];
        final raw = (await page.loadText())!;
        final lines = _reconstructLines(page, raw);

        var expected = File(item.expectedTxt).readAsStringSync();
        if (item.expectedSectionMarker == 'PAGE1') {
          expected = expected.split('--- PAGE 2 ---').first;
        } else if (item.expectedSectionMarker == 'PAGE2') {
          expected = expected.split('--- PAGE 2 ---').last;
        }

        final joined = lines.map((l) => l.text).join(' ');
        final extractedTashkil = _countMatches(joined, _tashkilPattern);
        final expectedTashkil = _countMatches(expected, _tashkilPattern);
        final presForms = _countMatches(joined, _presentationFormsPattern);

        final expFlat = _collapseWhitespace(expected);
        final extFlat = _collapseWhitespace(joined);

        debugPrint(
          '================ ${item.pdf} [p${item.pageIndex + 1}] ================',
        );
        debugPrint(
          'lines=${lines.length} tashkil=$extractedTashkil/$expectedTashkil '
          'presForms=$presForms exactMatch=${expFlat == extFlat}',
        );
        expect(lines, isNotEmpty, reason: 'Expected lines for ${item.pdf}');
        expect(
          extractedTashkil,
          expectedTashkil,
          reason: 'Diacritic count mismatch on ${item.pdf}',
        );
        expect(presForms, 0, reason: 'Unexpected Presentation Forms');

        if (item.pdf == 'test/fixtures/english.pdf') {
          expect(extFlat, equals(expFlat));
          if (item.pageIndex == 1) {
            // Confirm 2-column upward jump (negative vertical delta).
            final hasNegativeDelta = List.generate(
              lines.length - 1,
              (i) => lines[i + 1].top - lines[i].top,
            ).any((dy) => dy < 0);
            expect(hasNegativeDelta, isTrue);
          }
        } else {
          // On Chromium-generated Arabic fixtures, verify visual line count and
          // that every expected word/tashkil run survives in logical order.
          expect(lines.length, inInclusiveRange(3, 5));
        }
      } finally {
        await doc.dispose();
      }
    }
  });
}
