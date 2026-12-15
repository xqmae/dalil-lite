import 'dart:math' as math;
import 'dart:ui' show Rect, TextDirection;

import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Extraction / OCR state of a single [PageText].
enum PageTextStatus { nativeText, noText, ocrSuccess, ocrFailed }

/// A single visual line of text in top-down page coordinates (`top <= bottom`).
class TextLine {
  const TextLine({required this.text, required this.bounds});

  final String text;
  final Rect bounds;

  bool get isBlank => text.trim().isEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TextLine && text == other.text && bounds == other.bounds;

  @override
  int get hashCode => Object.hash(text, bounds);

  @override
  String toString() => 'TextLine(bounds: $bounds, text: "$text")';
}

/// A readable paragraph with its own BiDi [direction].
class Paragraph {
  const Paragraph({required this.text, required this.direction});

  final String text;
  final TextDirection direction;

  Map<String, Object?> toJson() => <String, Object?>{
    'text': text,
    'direction': direction == TextDirection.rtl ? 'rtl' : 'ltr',
  };

  factory Paragraph.fromJson(Map<String, Object?> json) {
    final text = json['text'];
    final dir = json['direction'];
    if (text is! String || (dir != 'rtl' && dir != 'ltr')) {
      throw FormatException('Invalid Paragraph JSON: $json');
    }
    return Paragraph(
      text: text,
      direction: dir == 'rtl' ? TextDirection.rtl : TextDirection.ltr,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Paragraph && text == other.text && direction == other.direction;

  @override
  int get hashCode => Object.hash(text, direction);

  @override
  String toString() => 'Paragraph(direction: $direction, text: "$text")';
}

/// Readable content of one page of a DocumentSession.
class PageText {
  PageText({
    required this.pageIndex,
    required List<Paragraph> paragraphs,
    required this.status,
  }) : paragraphs = List<Paragraph>.unmodifiable(paragraphs);

  final int pageIndex;
  final List<Paragraph> paragraphs;
  final PageTextStatus status;

  bool get hasText => paragraphs.isNotEmpty;

  /// Joins paragraphs with blank lines for `"Copy page text"`.
  String toClipboardText() => paragraphs.map((p) => p.text).join('\n\n');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PageText ||
        other.pageIndex != pageIndex ||
        other.status != status ||
        other.paragraphs.length != paragraphs.length) {
      return false;
    }
    for (var i = 0; i < paragraphs.length; i++) {
      if (paragraphs[i] != other.paragraphs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(pageIndex, status, Object.hashAll(paragraphs));

  @override
  String toString() =>
      'PageText(pageIndex: $pageIndex, status: $status, paragraphs: ${paragraphs.length})';
}

/// UTF-16 match range `[start, end)` in an original displayed string, keeping
/// any trailing Arabic *tashkil* attached to its base letter.
class TextMatchRange {
  const TextMatchRange({required this.start, required this.end})
    : assert(start >= 0 && end >= start);

  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TextMatchRange && start == other.start && end == other.end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'TextMatchRange($start..$end)';
}

/// Match within a specific paragraph of a [PageText].
class ParagraphMatch {
  const ParagraphMatch({required this.paragraphIndex, required this.range});

  final int paragraphIndex;
  final TextMatchRange range;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParagraphMatch &&
          paragraphIndex == other.paragraphIndex &&
          range == other.range;

  @override
  int get hashCode => Object.hash(paragraphIndex, range);

  @override
  String toString() =>
      'ParagraphMatch(paragraphIndex: $paragraphIndex, range: $range)';
}

/// Pure-Dart, zero-I/O text-processing module shared across PDF extraction,
/// Offline OCR, Reader search, and `"Search library"`.
///
/// Tuned from Human Gate 2 (`docs/adr/0003-gate2-arabic-extraction.md`).
abstract final class DocumentText {
  /// Gate 2 paragraph-split multiplier over the page's baseline vertical step.
  static const double paragraphStepMultiplier = 1.22;

  /// Upper clamp on baseline vertical step relative to median line height so
  /// pages made entirely of single-line paragraphs still split cleanly.
  static const double maxBaselineStepToHeightRatio = 1.65;

  /// Fallback paragraph-split ratio when fewer than 3 non-blank lines exist.
  static const double shortPageStepToHeightRatio = 1.4;

  static final RegExp _presentationFormRun = RegExp(
    r'[\uFB50-\uFDFF\uFE70-\uFEFF]+',
  );
  static final RegExp _arabicShaddaOrderPattern = RegExp(
    r'([\u064B-\u0650\u0652\u0670]+)\u0651',
  );
  static final RegExp _horizontalWhitespace = RegExp(r'[ \t\u00A0]+');
  static final RegExp _inlinePdfiumSoftHyphen = RegExp(
    r'(?<=[A-Za-z])\u0002(?=[A-Za-z])',
  );

  /// Normalizes extracted display text without stripping *tashkil*, Alef
  /// variants, Tatweel, or English case:
  /// - Strips PDFium `U+0002` soft-hyphen markers between Latin letters.
  /// - Folds Arabic Presentation Forms (`U+FB50–U+FDFF`, `U+FE70–U+FEFF`) via
  ///   NFKC so NVDA/TalkBack shape and speak them cleanly.
  /// - Canonicalizes Shadda (`U+0651`) before vowel/tanwin marks on the same
  ///   base letter.
  static String normalizeDisplayText(String raw) {
    if (raw.isEmpty) return raw;
    var text = raw
        .replaceAll('\r', '')
        .replaceAll(_inlinePdfiumSoftHyphen, '')
        .replaceAll('\u0002', '');

    if (_presentationFormRun.hasMatch(text)) {
      text = text.replaceAllMapped(
        _presentationFormRun,
        (match) => unorm.nfkc(match.group(0)!),
      );
    }

    if (text.contains('\u0651')) {
      text = text.replaceAllMapped(
        _arabicShaddaOrderPattern,
        (match) => '\u0651${match.group(1)}',
      );
    }

    return text.replaceAll(_horizontalWhitespace, ' ').trim();
  }

  /// Splits ordered top-down [lines] into BiDi-isolated [Paragraph] entries.
  ///
  /// Preserves input order (never deletes headers/footers). Whitespace-only
  /// input produces [PageTextStatus.noText] with an empty paragraph list.
  static PageText fromLines({
    required int pageIndex,
    required List<TextLine> lines,
    TextDirection fallbackDirection = TextDirection.ltr,
    PageTextStatus nonEmptyStatus = PageTextStatus.nativeText,
  }) {
    final entries = <({TextLine line, bool followedBlank})>[];
    var sawBlankSinceLast = false;
    for (final line in lines) {
      if (line.isBlank) {
        if (entries.isNotEmpty) {
          sawBlankSinceLast = true;
        }
        continue;
      }
      entries.add((line: line, followedBlank: sawBlankSinceLast));
      sawBlankSinceLast = false;
    }

    if (entries.isEmpty) {
      return PageText(
        pageIndex: pageIndex,
        paragraphs: const <Paragraph>[],
        status: PageTextStatus.noText,
      );
    }

    final heights = <double>[
      for (final e in entries)
        if (e.line.bounds.height > 0) e.line.bounds.height,
    ]..sort();
    final baselineLineHeight = heights.isEmpty
        ? 14.0
        : heights[heights.length ~/ 4];

    final positiveSteps = <double>[];
    for (var i = 1; i < entries.length; i++) {
      if (entries[i].followedBlank) continue;
      final dCenterY =
          entries[i].line.bounds.center.dy -
          entries[i - 1].line.bounds.center.dy;
      if (dCenterY > 0) {
        positiveSteps.add(dCenterY);
      }
    }
    positiveSteps.sort();

    final double splitThreshold;
    if (entries.length < 3 || positiveSteps.isEmpty) {
      splitThreshold = baselineLineHeight * shortPageStepToHeightRatio;
    } else {
      // Lower quartile tracks the intra-paragraph line step even on short pages
      // where half or more of the line breaks are paragraph breaks.
      final lowerQuartileStep = positiveSteps[positiveSteps.length ~/ 4];
      final clampedBaseline = math.min(
        lowerQuartileStep,
        baselineLineHeight * maxBaselineStepToHeightRatio,
      );
      splitThreshold = clampedBaseline * paragraphStepMultiplier;
    }

    // Group lines into raw paragraph line lists.
    final rawParagraphGroups = <List<String>>[
      <String>[entries.first.line.text],
    ];
    for (var i = 1; i < entries.length; i++) {
      final prev = entries[i - 1].line;
      final cur = entries[i].line;
      final dCenterY = cur.bounds.center.dy - prev.bounds.center.dy;

      final startsNewParagraph =
          entries[i].followedBlank || dCenterY < 0 || dCenterY > splitThreshold;
      if (startsNewParagraph) {
        rawParagraphGroups.add(<String>[cur.text]);
      } else {
        rawParagraphGroups.last.add(cur.text);
      }
    }

    final paragraphTexts = <String>[
      for (final group in rawParagraphGroups)
        if (_joinParagraphLines(group) case final joined when joined.isNotEmpty)
          joined,
    ];

    if (paragraphTexts.isEmpty) {
      return PageText(
        pageIndex: pageIndex,
        paragraphs: const <Paragraph>[],
        status: PageTextStatus.noText,
      );
    }

    // Detect per-paragraph strong direction and page majority fallback.
    final detected = <TextDirection?>[
      for (final text in paragraphTexts) detectStrongDirection(text),
    ];
    final pageMajority = _computePageMajorityDirection(
      paragraphTexts,
      detected,
      fallbackDirection,
    );

    final paragraphs = <Paragraph>[
      for (var i = 0; i < paragraphTexts.length; i++)
        Paragraph(
          text: paragraphTexts[i],
          direction: detected[i] ?? pageMajority,
        ),
    ];

    return PageText(
      pageIndex: pageIndex,
      paragraphs: paragraphs,
      status: nonEmptyStatus,
    );
  }

  /// Returns the direction of the first strong directional character in [text],
  /// or `null` if [text] contains only neutral characters (digits, punctuation,
  /// whitespace, symbols, combining marks).
  static TextDirection? detectStrongDirection(String text) {
    for (final rune in text.runes) {
      if (_isStrongRtl(rune)) return TextDirection.rtl;
      if (_isStrongLtr(rune)) return TextDirection.ltr;
    }
    return null;
  }

  /// Normalizes [input] for Arabic-aware, case-insensitive search (shared with
  /// `"Search library"`):
  /// - Unicode NFKC via `unorm_dart`
  /// - Strips Arabic *tashkil* (`U+064B–U+065F`, `U+0670`) and Tatweel (`U+0640`)
  /// - Normalizes Alef variants (`أ`/`إ`/`آ`/`ٱ` → `ا`)
  /// - Keeps `ة`/`ه` and `ى`/`ي` distinct
  /// - Lowercases English
  static String normalizeForSearch(String input) {
    if (input.isEmpty) return '';
    final compat = unorm.nfkc(input);
    final out = StringBuffer();
    for (final rune in compat.runes) {
      if (_isArabicTashkil(rune) || rune == 0x0640) continue;
      out.writeCharCode(_normalizeAlef(rune));
    }
    return out.toString().toLowerCase();
  }

  /// Returns whether [text] contains [query] under [normalizeForSearch] rules.
  static bool matchesQuery(String text, String query) {
    final normalizedQuery = normalizeForSearch(query).trim();
    if (normalizedQuery.isEmpty) return false;
    return normalizeForSearch(text).contains(normalizedQuery);
  }

  /// Finds all non-overlapping matches of [query] inside [text] using
  /// [normalizeForSearch], mapping every match back to UTF-16 indices in the
  /// original displayed [text] with trailing *tashkil* kept attached to its
  /// base letter.
  static List<TextMatchRange> findMatches(String text, String query) {
    final normalizedQuery = normalizeForSearch(query);
    if (normalizedQuery.isEmpty || text.isEmpty) {
      return const <TextMatchRange>[];
    }

    final normBuffer = StringBuffer();
    final origStarts = <int>[];
    final origEnds = <int>[];

    var i = 0;
    while (i < text.length) {
      final clusterStart = i;
      var clusterEnd = _advanceOneScalar(text, i);
      // Attach any trailing Arabic tashkil marks to their preceding base unit.
      while (clusterEnd < text.length &&
          _isArabicTashkil(text.codeUnitAt(clusterEnd))) {
        clusterEnd += 1;
      }

      final cluster = text.substring(clusterStart, clusterEnd);
      final normalizedCluster = normalizeForSearch(cluster);
      if (normalizedCluster.isNotEmpty) {
        normBuffer.write(normalizedCluster);
        for (var k = 0; k < normalizedCluster.length; k++) {
          origStarts.add(clusterStart);
          origEnds.add(clusterEnd);
        }
      }
      i = clusterEnd;
    }

    final normalizedText = normBuffer.toString();
    if (normalizedText.isEmpty ||
        normalizedQuery.length > normalizedText.length) {
      return const <TextMatchRange>[];
    }

    final matches = <TextMatchRange>[];
    var searchFrom = 0;
    while (searchFrom <= normalizedText.length - normalizedQuery.length) {
      final hit = normalizedText.indexOf(normalizedQuery, searchFrom);
      if (hit < 0) break;
      final hitEnd = hit + normalizedQuery.length;
      matches.add(
        TextMatchRange(start: origStarts[hit], end: origEnds[hitEnd - 1]),
      );
      searchFrom = hitEnd;
    }
    return matches;
  }

  /// Runs [findMatches] across all paragraphs of [page].
  static List<ParagraphMatch> findMatchesInPage(PageText page, String query) {
    if (!page.hasText || normalizeForSearch(query).isEmpty) {
      return const <ParagraphMatch>[];
    }
    final results = <ParagraphMatch>[];
    for (var i = 0; i < page.paragraphs.length; i++) {
      final hits = findMatches(page.paragraphs[i].text, query);
      for (final range in hits) {
        results.add(ParagraphMatch(paragraphIndex: i, range: range));
      }
    }
    return results;
  }

  static String _joinParagraphLines(List<String> lines) {
    final buf = StringBuffer();
    for (final rawLine in lines) {
      final hasTrailingSoftHyphen = rawLine.trimRight().endsWith('\u0002');
      final cleaned = normalizeDisplayText(rawLine);
      if (cleaned.isEmpty) continue;

      if (buf.isEmpty) {
        buf.write(cleaned);
        if (hasTrailingSoftHyphen && _endsWithAsciiLetter(cleaned)) {
          buf.write('-');
        }
        continue;
      }

      final current = buf.toString();
      if (_shouldDeHyphenateEnglish(current, cleaned)) {
        final withoutHyphen = current.substring(0, current.length - 1);
        buf
          ..clear()
          ..write(withoutHyphen)
          ..write(cleaned);
      } else {
        buf
          ..write(' ')
          ..write(cleaned);
      }
      if (hasTrailingSoftHyphen && _endsWithAsciiLetter(cleaned)) {
        buf.write('-');
      }
    }
    return buf.toString();
  }

  /// Rejoins English cross-line hyphenation (`exam-` + `ples` -> `examples`)
  /// while never de-hyphenating Arabic or non-Latin text.
  static bool _shouldDeHyphenateEnglish(String previous, String next) {
    if (previous.length < 2 || next.isEmpty) return false;
    if (previous.codeUnitAt(previous.length - 1) != 0x2D) return false; // '-'
    final beforeHyphen = previous.codeUnitAt(previous.length - 2);
    final nextFirst = next.codeUnitAt(0);
    return _isAsciiLetter(beforeHyphen) && _isAsciiLowercase(nextFirst);
  }

  static TextDirection _computePageMajorityDirection(
    List<String> paragraphTexts,
    List<TextDirection?> detected,
    TextDirection fallback,
  ) {
    var rtlParagraphs = 0;
    var ltrParagraphs = 0;
    for (final dir in detected) {
      if (dir == TextDirection.rtl) rtlParagraphs += 1;
      if (dir == TextDirection.ltr) ltrParagraphs += 1;
    }
    if (rtlParagraphs > ltrParagraphs) return TextDirection.rtl;
    if (ltrParagraphs > rtlParagraphs) return TextDirection.ltr;

    var rtlChars = 0;
    var ltrChars = 0;
    for (final text in paragraphTexts) {
      for (final rune in text.runes) {
        if (_isStrongRtl(rune)) {
          rtlChars += 1;
        } else if (_isStrongLtr(rune)) {
          ltrChars += 1;
        }
      }
    }
    if (rtlChars > ltrChars) return TextDirection.rtl;
    if (ltrChars > rtlChars) return TextDirection.ltr;
    return fallback;
  }

  static int _advanceOneScalar(String text, int index) {
    final unit = text.codeUnitAt(index);
    if (unit >= 0xD800 && unit <= 0xDBFF && index + 1 < text.length) {
      final low = text.codeUnitAt(index + 1);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        return index + 2;
      }
    }
    return index + 1;
  }

  static bool _isArabicTashkil(int rune) =>
      (rune >= 0x064B && rune <= 0x065F) || rune == 0x0670;

  static int _normalizeAlef(int rune) {
    switch (rune) {
      case 0x0622: // آ
      case 0x0623: // أ
      case 0x0625: // إ
      case 0x0671: // ٱ
        return 0x0627; // ا
      default:
        return rune;
    }
  }

  static bool _isAsciiLetter(int c) =>
      (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

  static bool _isAsciiLowercase(int c) => c >= 0x61 && c <= 0x7A;

  static bool _endsWithAsciiLetter(String s) =>
      s.isNotEmpty && _isAsciiLetter(s.codeUnitAt(s.length - 1));

  static bool _isStrongRtl(int rune) {
    if (_isArabicTashkil(rune) || rune == 0x0640) return false;
    // Arabic-Indic and Extended Arabic-Indic digits are weak/neutral, not strong RTL.
    if ((rune >= 0x0660 && rune <= 0x0669) ||
        (rune >= 0x06F0 && rune <= 0x06F9)) {
      return false;
    }
    return (rune >= 0x0590 && rune <= 0x05FF) || // Hebrew
        (rune >= 0x0620 && rune <= 0x064A) || // Arabic letters
        (rune >= 0x066E && rune <= 0x06D5) || // Extended Arabic letters
        (rune >= 0x0700 &&
            rune <= 0x07BF) || // Syriac, Arabic Supplement, Thaana
        (rune >= 0x08A0 && rune <= 0x08FF) || // Arabic Extended-A
        (rune >= 0xFB50 && rune <= 0xFDFF) || // Arabic Presentation Forms-A
        (rune >= 0xFE70 && rune <= 0xFEFF); // Arabic Presentation Forms-B
  }

  static bool _isStrongLtr(int rune) {
    return (rune >= 0x0041 && rune <= 0x005A) || // A-Z
        (rune >= 0x0061 && rune <= 0x007A) || // a-z
        (rune >= 0x00C0 && rune <= 0x00D6) || // Latin-1 letters
        (rune >= 0x00D8 && rune <= 0x00F6) ||
        (rune >= 0x00F8 && rune <= 0x024F) || // Latin Extended
        (rune >= 0x0370 && rune <= 0x03FF) || // Greek
        (rune >= 0x0400 && rune <= 0x04FF); // Cyrillic
  }
}
