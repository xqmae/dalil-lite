import 'package:dalil_lite/session/pdfrx_pdf_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

/// Helper constructing synthetic PDF bottom-up [PdfRect]s for a string where
/// glyphs advance either right-to-left (`stepX < 0`, logical order) or
/// left-to-right (`stepX > 0`, visual-LTR order).
(String, List<PdfRect>) _buildLines({
  required List<String> lines,
  required double startX,
  required double stepX,
  required double topY,
  required double lineHeight,
  required double lineStep,
  double charWidth = 6.0,
  double spaceWidth = 5.0,
}) {
  final textBuf = StringBuffer();
  final rects = <PdfRect>[];

  for (var li = 0; li < lines.length; li++) {
    if (li > 0) {
      textBuf.write('\n');
      rects.add(const PdfRect(0, 0, 0, 0));
    }
    final line = lines[li];
    final yTop = topY - li * lineStep;
    final yBot = yTop - lineHeight;
    var x = startX;

    for (var ci = 0; ci < line.length; ci++) {
      final code = line.codeUnitAt(ci);
      textBuf.writeCharCode(code);
      if (code == 0x20) {
        rects.add(PdfRect(x, yTop, x, yBot));
        x += stepX.sign * spaceWidth;
        continue;
      }
      final isMark = (code >= 0x064B && code <= 0x065F) || code == 0x0670;
      if (isMark) {
        // Combining mark sits over the previous glyph without advancing X.
        final prev = rects.isNotEmpty
            ? rects.last
            : PdfRect(x, yTop, x + charWidth, yBot);
        rects.add(prev);
        continue;
      }
      final left = stepX < 0 ? x - charWidth : x;
      final right = stepX < 0 ? x : x + charWidth;
      rects.add(PdfRect(left, yTop, right, yBot));
      x += stepX;
    }
  }

  return (textBuf.toString(), rects);
}

void main() {
  test('clean single-spaced logical-order Arabic preserves exact spaces and never false-triggers geometry reconstruction', () {
    // Line step 13pt with 11.5pt glyphs -> 1.5pt vertical gap (< 4pt!),
    // which previously false-triggered `sameYBreaks >= 2`.
    final inputLines = <String>[
      'دَلِيلُ القِرَاءَةِ المَيْسُورَةِ بِالتَّشْكِيلِ',
      'أَخْبَرَ الأُسْتَاذُ الطُّلَّابَ أَنَّ القِرَاءَةَ الوَاضِحَةَ تَحْفَظُ التَّشْكِيلَ الكَامِلَ.',
      'إِسْلَامُ وَآفَاقُ العِلْمِ تَبْدَأُ بِقَوْلِهِ: ٱقْرَأْ بِتَأَنٍّ.',
    ];
    final (fullText, charRects) = _buildLines(
      lines: inputLines,
      startX: 540,
      stepX: -6.5,
      topY: 750,
      lineHeight: 11.5,
      lineStep: 13.0,
    );

    final extracted = extractLinesFromRawForTest(
      pageHeight: 842,
      fullText: fullText,
      charRects: charRects,
    );

    expect(extracted.map((l) => l.text).toList(), inputLines);
  });

  test('clean visual-LTR Arabic stream preserves explicit spaces, keeps overlapping clusters in order, mirrors brackets, and preserves LTR runs', () {
    // Visual-LTR encoding where each [base + marks] cluster stays intact and
    // LTR runs ("Dalil Lite (1.0)") stay LTR while standalone RTL parens ")42("
    // are mirrored in visual order:
    final w1 = <String>['يَ', 'سْ', 'تَ', 'خْ', 'دِ', 'مُ'].reversed.join();
    final w2 = <String>['بَ', 'رْ', 'نَ', 'ا', 'مَ', 'جُ'].reversed.join();
    final w3 = <String>['لِ', 'قِ', 'رَ', 'ا', 'ءَ', 'ةِ'].reversed.join();
    final w4 = <String>['مَ', 'لَ', 'فًّ', 'ا'].reversed.join();
    final visualLine = 'PDF $w4 )42( $w3 Dalil Lite (1.0) $w2 $w1';
    final (fullText, charRects) = _buildLines(
      lines: <String>[visualLine],
      startX: 60,
      stepX: 6.5,
      topY: 750,
      lineHeight: 12.0,
      lineStep: 18.0,
    );

    final extracted = extractLinesFromRawForTest(
      pageHeight: 842,
      fullText: fullText,
      charRects: charRects,
    );

    expect(extracted.length, 1);
    expect(
      extracted.single.text,
      'يَسْتَخْدِمُ بَرْنَامَجُ Dalil Lite (1.0) لِقِرَاءَةِ (42) مَلَفًّا PDF',
    );
  });

  test('clean visual-LTR Arabic inserts spaces on wide TJ positioning jumps without disconnecting tight intra-word non-joining letters', () {
    // Two visual-LTR Arabic words separated by a 10pt TJ jump (no 0x20 char),
    // while letters inside each word (including non-joining ا/ر/و) have small
    // intra-word gaps (<= 2.5pt).
    final wordLeft = 'مالس'; // سلام
    final wordRight = 'باور'; // رواب
    final fullText = '$wordLeft$wordRight';
    final rects = <PdfRect>[];
    var x = 100.0;
    for (var i = 0; i < wordLeft.length; i++) {
      rects.add(PdfRect(x, 750, x + 6.0, 738));
      x += 8.0; // 2pt intra-word gap
    }
    x += 10.0; // 12pt wide inter-word TJ gap (> 0.55 * 12 = 6.6pt)
    for (var i = 0; i < wordRight.length; i++) {
      rects.add(PdfRect(x, 750, x + 6.0, 738));
      x += 8.0; // 2pt intra-word gap
    }

    final extracted = extractLinesFromRawForTest(
      pageHeight: 842,
      fullText: fullText,
      charRects: rects,
    );

    expect(extracted.length, 1);
    expect(extracted.single.text, 'رواب سلام');
  });
}
