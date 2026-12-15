import 'dart:ui' show Rect, TextDirection;

import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter_test/flutter_test.dart';

TextLine _line(
  String text, {
  required double top,
  required double bottom,
  double left = 50,
  double right = 500,
}) {
  return TextLine(text: text, bounds: Rect.fromLTRB(left, top, right, bottom));
}

void main() {
  group('DocumentText.fromLines — paragraphs, columns & whitespace', () {
    test('returns noText for empty or whitespace-only pages', () {
      final emptyPage = DocumentText.fromLines(
        pageIndex: 0,
        lines: const <TextLine>[],
      );
      expect(emptyPage.status, PageTextStatus.noText);
      expect(emptyPage.paragraphs, isEmpty);
      expect(emptyPage.hasText, isFalse);

      final blankPage = DocumentText.fromLines(
        pageIndex: 2,
        lines: <TextLine>[
          _line('   ', top: 40, bottom: 56),
          _line('\t\n  ', top: 70, bottom: 86),
        ],
      );
      expect(blankPage.pageIndex, 2);
      expect(blankPage.status, PageTextStatus.noText);
      expect(blankPage.paragraphs, isEmpty);
    });

    test('splits English paragraphs by Gate 2 vertical step and rejoins hyphenation', () {
      // Mirrors Gate 2 empirical geometry from english.pdf page 1.
      final page = DocumentText.fromLines(
        pageIndex: 0,
        lines: <TextLine>[
          _line('Dalil Lite Heading', top: 70.5, bottom: 91.2),
          _line(
            'Dalil Lite extracts readable paragraphs',
            top: 119.2,
            bottom: 135.0,
          ),
          _line('without losing focus.', top: 149.2, bottom: 165.0),
          _line(
            'Careful hyphen-handling keeps exam-',
            top: 221.8,
            bottom: 237.7,
          ),
          _line('ples intact across lines.', top: 252.0, bottom: 267.7),
          _line(
            'PDFium soft\u0002hyphen and end\u0002',
            top: 281.2,
            bottom: 296.9,
          ),
          _line('ing words rejoin cleanly.', top: 311.2, bottom: 326.9),
          _line('2026 — (1)', top: 355.0, bottom: 369.3),
        ],
      );

      expect(page.status, PageTextStatus.nativeText);
      expect(page.paragraphs, hasLength(4));
      expect(page.paragraphs[0].text, 'Dalil Lite Heading');
      expect(
        page.paragraphs[1].text,
        'Dalil Lite extracts readable paragraphs without losing focus.',
      );
      expect(
        page.paragraphs[2].text,
        'Careful hyphen-handling keeps examples intact across lines. '
        'PDFium softhyphen and ending words rejoin cleanly.',
      );
      expect(page.paragraphs[3].text, '2026 — (1)');
      expect(page.paragraphs[3].direction, TextDirection.ltr);
    });

    test(
      'preserves hyphenated English compounds and never de-hyphenates Arabic',
      () {
        final page = DocumentText.fromLines(
          pageIndex: 0,
          lines: <TextLine>[
            _line('Uses High-', top: 100, bottom: 116),
            _line('Contrast themes and UTF-', top: 130, bottom: 146),
            _line('16 spans.', top: 160, bottom: 176),
            _line('القِرَاءَةُ -', top: 220, bottom: 242),
            _line('العَرَبِيَّةُ مَحْفُوظَةٌ.', top: 252, bottom: 274),
          ],
        );

        expect(page.paragraphs, hasLength(2));
        expect(
          page.paragraphs[0].text,
          'Uses High- Contrast themes and UTF- 16 spans.',
        );
        expect(
          page.paragraphs[1].text,
          DocumentText.normalizeDisplayText(
            'القِرَاءَةُ - العَرَبِيَّةُ مَحْفُوظَةٌ.',
          ),
        );
        expect(page.paragraphs[1].direction, TextDirection.rtl);
      },
    );

    test('splits 2-column layouts on negative vertical delta without merging columns', () {
      // Mirrors Gate 2 empirical geometry from english.pdf page 2.
      final page = DocumentText.fromLines(
        pageIndex: 1,
        lines: <TextLine>[
          _line('Two-Column Heading', top: 69.0, bottom: 85.7),
          _line(
            'Left col p1 line 1',
            top: 112.3,
            bottom: 128.2,
            left: 52,
            right: 258,
          ),
          _line(
            'Left col p1 line 2.',
            top: 142.3,
            bottom: 158.2,
            left: 52,
            right: 258,
          ),
          _line(
            'Left col p2 line 1.',
            top: 215.1,
            bottom: 231.0,
            left: 52,
            right: 258,
          ),
          // Negative vertical delta jumping to top of right column:
          _line(
            'Right col p1 line 1',
            top: 112.5,
            bottom: 128.2,
            left: 313,
            right: 525,
          ),
          _line(
            'Right col p1 line 2.',
            top: 142.3,
            bottom: 158.2,
            left: 313,
            right: 525,
          ),
        ],
      );

      expect(page.paragraphs, hasLength(4));
      expect(page.paragraphs[0].text, 'Two-Column Heading');
      expect(page.paragraphs[1].text, 'Left col p1 line 1 Left col p1 line 2.');
      expect(page.paragraphs[2].text, 'Left col p2 line 1.');
      expect(
        page.paragraphs[3].text,
        'Right col p1 line 1 Right col p1 line 2.',
      );
    });

    test('splits pages composed solely of single-line paragraphs and explicit blanks', () {
      // Mirrors encrypted.pdf / large_300_pages p250 (3 single-line paragraphs).
      final singleLinePage = DocumentText.fromLines(
        pageIndex: 0,
        lines: <TextLine>[
          _line('Encrypted Dalil Lite Fixture', top: 70.5, bottom: 91.2),
          _line('هَذَا المَلَفُّ مَحْمِيٌّ.', top: 112.1, bottom: 140.3),
          _line('Remember password OFF.', top: 162.7, bottom: 178.5),
        ],
      );
      expect(singleLinePage.paragraphs, hasLength(3));

      // Explicit blank line forces split even with tight vertical spacing.
      final blankSplit = DocumentText.fromLines(
        pageIndex: 0,
        lines: <TextLine>[
          _line('Line one', top: 100, bottom: 116),
          _line('', top: 116, bottom: 130),
          _line('Line two', top: 130, bottom: 146),
        ],
      );
      expect(blankSplit.paragraphs, hasLength(2));
      expect(blankSplit.toClipboardText(), 'Line one\n\nLine two');
    });

    test('preserves Arabic tashkil, canonicalizes Shadda, and folds Presentation Forms', () {
      // Includes Arabic Presentation Forms: ﻻ (U+FEFB), ﻋ (U+FECB), ﺮ (U+FEAE), ﺒ (U+FE91), ﻲ (U+FEF2)
      // and non-canonical vowel-before-shadda (fatha U+064E before shadda U+0651).
      final page = DocumentText.fromLines(
        pageIndex: 0,
        lines: <TextLine>[
          _line(
            'دَلِيلُ القِرَاءَةِ بِالت\u064E\u0651شْكِيلِ',
            top: 62.5,
            bottom: 95.0,
          ),
          _line('أَخْبَرَ الأُسْتَاذُ الطُّلَّابَ.', top: 112.2, bottom: 134.9),
          _line('وَتُحَافِظُ عَلَى الفَرْقِ.', top: 145.6, bottom: 167.8),
          _line(
            'صيغة \uFEFB و \uFECB\uFEAE\uFE91\uFEF2',
            top: 185.0,
            bottom: 211.0,
          ),
        ],
      );

      expect(page.paragraphs, hasLength(3));
      // Shadda moved before fatha (U+0651 + U+064E), all tashkil preserved.
      expect(
        page.paragraphs[0].text,
        'دَلِيلُ القِرَاءَةِ بِالت\u0651\u064Eشْكِيلِ',
      );
      expect(
        page.paragraphs[1].text,
        DocumentText.normalizeDisplayText(
          'أَخْبَرَ الأُسْتَاذُ الطُّلَّابَ. وَتُحَافِظُ عَلَى الفَرْقِ.',
        ),
      );
      // Presentation Forms folded to standard Arabic without altering surrounding text.
      expect(page.paragraphs[2].text, 'صيغة لا و عربي');
      for (final p in page.paragraphs) {
        expect(p.direction, TextDirection.rtl);
      }
    });
  });

  group('DocumentText — per-paragraph BiDi direction & neutral fallback', () {
    test('isolates RTL and LTR paragraphs independently of fallback UI locale', () {
      final lines = <TextLine>[
        _line(
          '1. يَسْتَخْدِمُ Dalil Lite لِقِرَاءَةِ PDF.',
          top: 60,
          bottom: 82,
        ),
        _line(
          '2. The Arabic term تَشْكِيل means diacritics.',
          top: 120,
          bottom: 136,
        ),
        _line('2026-12-15 / (42)', top: 180, bottom: 196),
      ];

      final withLtrUi = DocumentText.fromLines(
        pageIndex: 0,
        lines: lines,
        fallbackDirection: TextDirection.ltr,
      );
      final withRtlUi = DocumentText.fromLines(
        pageIndex: 0,
        lines: lines,
        fallbackDirection: TextDirection.rtl,
      );

      // Strong paragraphs never flip when UI language switches.
      expect(withLtrUi.paragraphs[0].direction, TextDirection.rtl);
      expect(withLtrUi.paragraphs[1].direction, TextDirection.ltr);
      expect(withRtlUi.paragraphs[0].direction, TextDirection.rtl);
      expect(withRtlUi.paragraphs[1].direction, TextDirection.ltr);

      // Neutral paragraph falls back to page majority (tied 1-1 -> English has
      // more strong letters here, so both resolve identically to LTR).
      expect(withLtrUi.paragraphs[2].direction, TextDirection.ltr);
      expect(withRtlUi.paragraphs[2].direction, TextDirection.ltr);
    });

    test('neutral paragraph inherits Arabic page majority, or fallback when all neutral', () {
      final arabicMajority = DocumentText.fromLines(
        pageIndex: 0,
        lines: <TextLine>[
          _line('الفَصْلُ الأَوَّلُ', top: 60, bottom: 82),
          _line('فِقْرَةٌ عَرَبِيَّةٌ ثَانِيَةٌ', top: 120, bottom: 142),
          _line('English note', top: 180, bottom: 196),
          _line('٢٠٢٦ — (42)', top: 240, bottom: 256),
        ],
        fallbackDirection: TextDirection.ltr,
      );
      expect(arabicMajority.paragraphs[3].direction, TextDirection.rtl);

      final allNeutral = DocumentText.fromLines(
        pageIndex: 0,
        lines: <TextLine>[_line('2026 — (42)', top: 60, bottom: 76)],
        fallbackDirection: TextDirection.rtl,
      );
      expect(allNeutral.paragraphs.single.direction, TextDirection.rtl);
    });
  });

  group('DocumentText — Arabic-normalized search & tashkil highlight spans', () {
    test('normalizes tashkil, Tatweel, Alef variants, NFKC, and English case while keeping ة/ه and ى/ي distinct', () {
      expect(
        DocumentText.normalizeForSearch('بِالتَّشْكِيلِ العِـلْـمُ'),
        'بالتشكيل العلم',
      );
      expect(
        DocumentText.normalizeForSearch('أَخْبَرَ إِسْلَامُ آفَاقُ ٱقْرَأْ'),
        'اخبر اسلام افاق اقرا',
      );
      // ة vs ه and ى vs ي must remain distinct.
      expect(
        DocumentText.normalizeForSearch('مَدْرَسَةٌ'),
        isNot(DocumentText.normalizeForSearch('مَدْرَسَهٌ')),
      );
      expect(
        DocumentText.normalizeForSearch('عَلَى'),
        isNot(DocumentText.normalizeForSearch('عَلِيٍّ')),
      );
      // NFKC folds Presentation Forms and full-width Latin; lowercases English.
      expect(DocumentText.normalizeForSearch('Ｄａｌｉｌ \uFEFB'), 'dalil لا');
    });

    test('maps highlight spans back to original UTF-16 keeping trailing tashkil attached', () {
      const text = 'دَلِيلُ القِرَاءَةِ بِالتَّشْكِيلِ العِـلْـمِ';

      final tashkilHits = DocumentText.findMatches(text, 'تشكيل');
      expect(tashkilHits, hasLength(1));
      expect(
        text.substring(tashkilHits.single.start, tashkilHits.single.end),
        'تَّشْكِيلِ',
      );

      final tatweelHits = DocumentText.findMatches(text, 'العلم');
      expect(tatweelHits, hasLength(1));
      expect(
        text.substring(tatweelHits.single.start, tatweelHits.single.end),
        'العِـلْـمِ',
      );
    });

    test('matches Alef variants, Presentation Forms, surrogate-preceded Arabic, and keeps ة/ه & ى/ي distinct', () {
      const text =
          '📘 إِسْلَامُ وَآفَاقُ ٱقْرَأْ: مَدْرَسَةٌ، مِيَاهٌ، عَلَى وَعَلِيٍّ \uFEFB Dalil';

      final islamHits = DocumentText.findMatches(text, 'اسلام');
      expect(islamHits, hasLength(1));
      expect(
        text.substring(islamHits.single.start, islamHits.single.end),
        'إِسْلَامُ',
      );

      final iqraHits = DocumentText.findMatches(text, 'اقرا');
      expect(iqraHits, hasLength(1));
      expect(
        text.substring(iqraHits.single.start, iqraHits.single.end),
        'ٱقْرَأْ',
      );

      // ة != ه
      expect(DocumentText.findMatches(text, 'مدرسه'), isEmpty);
      expect(DocumentText.findMatches(text, 'مدرسة'), hasLength(1));

      // ى != ي
      final aliHits = DocumentText.findMatches(text, 'علي');
      expect(aliHits, hasLength(1));
      expect(
        text.substring(aliHits.single.start, aliHits.single.end),
        'عَلِيٍّ',
      );

      // Presentation Form ligature (1 UTF-16 unit -> 2 normalized chars); note
      // إِسْلَامُ also contains لَا, so both hits are located cleanly.
      final laHits = DocumentText.findMatches(text, 'لا');
      expect(laHits, hasLength(2));
      expect(text.substring(laHits[0].start, laHits[0].end), 'لَا');
      expect(text.substring(laHits[1].start, laHits[1].end), '\uFEFB');

      // Case-insensitive English without modifying display text
      final enHits = DocumentText.findMatches(text, 'DALIL');
      expect(enHits, hasLength(1));
      expect(text.substring(enHits.single.start, enHits.single.end), 'Dalil');

      // Empty/whitespace query
      expect(DocumentText.findMatches(text, ''), isEmpty);
      expect(DocumentText.matchesQuery(text, '   '), isFalse);
      expect(DocumentText.matchesQuery(text, 'افاق'), isTrue);
    });

    test('findMatchesInPage locates matches across multiple paragraphs', () {
      final page = PageText(
        pageIndex: 4,
        status: PageTextStatus.nativeText,
        paragraphs: const <Paragraph>[
          Paragraph(text: 'دَلِيلُ القِرَاءَةِ', direction: TextDirection.rtl),
          Paragraph(
            text: 'Dalil Lite — دَلِيلُ الطَّالِبِ',
            direction: TextDirection.ltr,
          ),
        ],
      );

      final hits = DocumentText.findMatchesInPage(page, 'دليل');
      expect(hits, hasLength(2));
      expect(hits[0].paragraphIndex, 0);
      expect(
        page.paragraphs[0].text.substring(
          hits[0].range.start,
          hits[0].range.end,
        ),
        'دَلِيلُ',
      );
      expect(hits[1].paragraphIndex, 1);
      expect(
        page.paragraphs[1].text.substring(
          hits[1].range.start,
          hits[1].range.end,
        ),
        'دَلِيلُ',
      );
    });

    test('Paragraph JSON round-trips cleanly', () {
      const original = Paragraph(
        text: 'فِقْرَةٌ عَرَبِيَّةٌ',
        direction: TextDirection.rtl,
      );
      expect(Paragraph.fromJson(original.toJson()), equals(original));
    });
  });
}
