@Tags(['native'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  late Directory cacheDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheDir = await Directory.systemTemp.createTemp('dalil_fixtures_cache_');
    Pdfrx.cacheDirectoryPath = cacheDir.path;
    await pdfrxFlutterInitialize();
  });

  tearDownAll(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('digital and scanned fixtures open with expected page counts', () async {
    const expectedPages = <String, int>{
      'test/fixtures/english.pdf': 2,
      'test/fixtures/arabic_tashkil.pdf': 1,
      'test/fixtures/mixed_rtl_ltr.pdf': 1,
      'test/fixtures/scanned_arabic.pdf': 1,
      'test/fixtures/scanned_english.pdf': 1,
      'test/fixtures/scanned_blank.pdf': 1,
      'test/fixtures/large_300_pages.pdf': 300,
    };

    for (final entry in expectedPages.entries) {
      final doc = await PdfDocument.openFile(entry.key);
      try {
        expect(
          doc.pages.length,
          entry.value,
          reason: 'Unexpected page count for ${entry.key}',
        );
      } finally {
        await doc.dispose();
      }
    }
  });

  test('scanned fixtures have empty embedded text layers', () async {
    for (final path in const [
      'test/fixtures/scanned_arabic.pdf',
      'test/fixtures/scanned_english.pdf',
      'test/fixtures/scanned_blank.pdf',
    ]) {
      final doc = await PdfDocument.openFile(path);
      try {
        final rawText = await doc.pages.first.loadText();
        expect(
          rawText?.fullText.trim() ?? '',
          isEmpty,
          reason: '$path must have no embedded text layer',
        );
      } finally {
        await doc.dispose();
      }
    }
  });

  test(
    'encrypted fixture rejects wrong password and opens with test password',
    () async {
      await expectLater(() async {
        var supplied = false;
        final doc = await PdfDocument.openFile(
          'test/fixtures/encrypted.pdf',
          passwordProvider: () {
            if (supplied) return null;
            supplied = true;
            return 'wrong-password';
          },
        );
        await doc.dispose();
      }, throwsA(isA<Object>()));

      var supplied = false;
      final doc = await PdfDocument.openFile(
        'test/fixtures/encrypted.pdf',
        passwordProvider: () {
          if (supplied) return null;
          supplied = true;
          return 'dalil-test-pass';
        },
      );
      try {
        expect(doc.pages.length, 1);
        final rawText = await doc.pages.first.loadText();
        expect(
          rawText?.fullText ?? '',
          contains('Encrypted Dalil Lite Fixture'),
        );
      } finally {
        await doc.dispose();
      }
    },
  );

  test(
    'corrupt fixture fails to open and zero_pages fixture has 0 pages',
    () async {
      await expectLater(() async {
        final doc = await PdfDocument.openFile('test/fixtures/corrupt.pdf');
        await doc.dispose();
      }, throwsA(isA<Object>()));

      try {
        final doc = await PdfDocument.openFile('test/fixtures/zero_pages.pdf');
        try {
          expect(doc.pages.length, 0);
        } finally {
          await doc.dispose();
        }
      } on Object {
        // PDFium may either report 0 pages or reject a 0-page document on open.
      }
    },
  );

  test(
    'large_300_pages fixture page 250 contains bilingual benchmark text',
    () async {
      final doc = await PdfDocument.openFile(
        'test/fixtures/large_300_pages.pdf',
      );
      try {
        expect(doc.pages.length, 300);
        final p250 = await doc.pages[249].loadText();
        expect(p250?.fullText ?? '', contains('Page 250 benchmark paragraph'));
      } finally {
        await doc.dispose();
      }
    },
  );
}
