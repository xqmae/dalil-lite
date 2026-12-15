import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bundled static Noto Sans Arabic fonts and license exist', () {
    for (final path in const [
      'assets/fonts/NotoSansArabic-Regular.ttf',
      'assets/fonts/NotoSansArabic-Bold.ttf',
      'assets/fonts/OFL.txt',
    ]) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: 'Missing $path');
      expect(file.lengthSync(), greaterThan(0), reason: 'Empty $path');
    }

    // Confirm static TrueType fonts (no OpenType `fvar` variable-font table).
    for (final fontPath in const [
      'assets/fonts/NotoSansArabic-Regular.ttf',
      'assets/fonts/NotoSansArabic-Bold.ttf',
    ]) {
      final bytes = File(fontPath).readAsBytesSync();
      expect(
        bytes.sublist(0, 4),
        equals([0x00, 0x01, 0x00, 0x00]),
        reason: '$fontPath should be a TrueType font',
      );
      expect(
        String.fromCharCodes(bytes).contains('fvar'),
        isFalse,
        reason: '$fontPath must be static (no fvar table)',
      );
    }
  });

  test('fixture generator, README, and all synthetic fixtures exist', () {
    for (final path in const [
      'tool/fixtures/generate_fixtures.py',
      'tool/fixtures/requirements.txt',
      'test/fixtures/README.md',
      'test/fixtures/english.pdf',
      'test/fixtures/english.txt',
      'test/fixtures/arabic_tashkil.pdf',
      'test/fixtures/arabic_tashkil.txt',
      'test/fixtures/mixed_rtl_ltr.pdf',
      'test/fixtures/mixed_rtl_ltr.txt',
      'test/fixtures/scanned_arabic.pdf',
      'test/fixtures/scanned_arabic.txt',
      'test/fixtures/scanned_english.pdf',
      'test/fixtures/scanned_english.txt',
      'test/fixtures/scanned_blank.pdf',
      'test/fixtures/encrypted.pdf',
      'test/fixtures/encrypted.txt',
      'test/fixtures/corrupt.pdf',
      'test/fixtures/zero_pages.pdf',
      'test/fixtures/large_300_pages.pdf',
      'test/fixtures/large_300_pages_p250.txt',
    ]) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: 'Missing $path');
      expect(file.lengthSync(), greaterThan(0), reason: 'Empty $path');
    }
  });
}
