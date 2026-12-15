@Tags(['native'])
library;

import 'dart:io';

import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/session/pdfrx_pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  late Directory cacheDir;
  late PdfrxPdfBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheDir = await Directory.systemTemp.createTemp('dalil_t06_cache_');
    Pdfrx.cacheDirectoryPath = cacheDir.path;
    await pdfrxFlutterInitialize();
  });

  setUp(() {
    backend = PdfrxPdfBackend();
  });

  tearDown(() {
    expect(
      backend.openHandleCount,
      0,
      reason: 'Every opened PDF handle must be closed (zero handle leaks).',
    );
  });

  tearDownAll(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('opens English, Arabic tashkil, and mixed fixtures and builds PageText cleanly', () async {
    // English (2 pages including hyphenation & 2-column jump)
    final enHandle = await backend.open('test/fixtures/english.pdf');
    try {
      expect(enHandle.pageCount, 2);
      final p1 = DocumentText.fromLines(
        pageIndex: 0,
        lines: await enHandle.loadTextLines(0),
      );
      expect(p1.status, PageTextStatus.nativeText);
      expect(
        p1.paragraphs.map((p) => p.text).join(' '),
        contains('examples intact'),
      );

      final p2 = DocumentText.fromLines(
        pageIndex: 1,
        lines: await enHandle.loadTextLines(1),
      );
      expect(p2.paragraphs.length, 5);
    } finally {
      await enHandle.close();
      await enHandle.close(); // idempotent
    }

    // Arabic with tashkil
    final arHandle = await backend.open('test/fixtures/arabic_tashkil.pdf');
    try {
      expect(arHandle.pageCount, 1);
      final lines = await arHandle.loadTextLines(0);
      expect(lines.length, 5);
      final page = DocumentText.fromLines(pageIndex: 0, lines: lines);
      expect(page.status, PageTextStatus.nativeText);
      expect(page.paragraphs.length, 3);
      final arText = page.toClipboardText();
      // Regression assertions for disconnected letters, crammed words, and
      // mark-to-base accuracy.
      expect(
        arText,
        contains('دَلِيلُ القِرَاءَةِ المَيْسُورَةِ بِالتَّشْكِيلِ'),
      );
      expect(arText, contains('الوَاضِحَةَ تَحْفَظُ التَّشْكِيلَ الكَامِلَ'));
      expect(
        arText,
        contains(
          'المَدْرَسَةُ بَيْنَ مِيَاهٍ صَافِيَةٍ وَمَدْرَسَةٍ كَبِيرَةٍ',
        ),
      );
      expect(
        DocumentText.matchesQuery(await arHandle.loadPlainText(0), 'التشكيل'),
        isTrue,
      );
    } finally {
      await arHandle.close();
    }

    // Mixed RTL/LTR fixture: numeric punctuation, sentence space, and neutral
    // RTL line restoration.
    final mixedHandle = await backend.open('test/fixtures/mixed_rtl_ltr.pdf');
    try {
      final mixedPage = DocumentText.fromLines(
        pageIndex: 0,
        lines: await mixedHandle.loadTextLines(0),
      );
      final mixedText = mixedPage.toClipboardText();
      expect(mixedText, contains('نَصٌّ مُخْتَلِطٌ عَرَبِيٌّ'));
      expect(mixedText, contains('Dalil Lite الإِصْدَارَ 1.0 لِقِرَاءَةِ'));
      expect(mixedText, contains('changes. The Arabic term تَشْكِيل refers'));
      expect(mixedText, contains('2026-12-15 / (42)'));
    } finally {
      await mixedHandle.close();
    }

    // Scanned fixture -> empty lines -> noText
    final scanHandle = await backend.open('test/fixtures/scanned_arabic.pdf');
    try {
      expect(scanHandle.pageCount, 1);
      expect(await scanHandle.loadTextLines(0), isEmpty);
      expect((await scanHandle.loadPlainText(0)).trim(), isEmpty);
    } finally {
      await scanHandle.close();
    }
  });

  test(
    'separates passwordRequired, wrongPassword, and unlocks encrypted fixture',
    () async {
      await expectLater(
        () => backend.open('test/fixtures/encrypted.pdf'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.reason,
            'reason',
            PdfOpenFailureReason.passwordRequired,
          ),
        ),
      );

      await expectLater(
        () =>
            backend.open('test/fixtures/encrypted.pdf', password: 'wrong-pass'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.reason,
            'reason',
            PdfOpenFailureReason.wrongPassword,
          ),
        ),
      );

      final unlocked = await backend.open(
        'test/fixtures/encrypted.pdf',
        password: 'dalil-test-pass',
      );
      try {
        expect(unlocked.pageCount, 1);
        final plain = await unlocked.loadPlainText(0);
        expect(plain, contains('Encrypted Dalil Lite Fixture'));
        expect(DocumentText.matchesQuery(plain, 'الملف'), isTrue);
      } finally {
        await unlocked.close();
      }
    },
  );

  test(
    'rejects corrupt, missing, and 0-page PDFs with invalidFile and zero leaks',
    () async {
      for (final path in const [
        'test/fixtures/corrupt.pdf',
        'test/fixtures/zero_pages.pdf',
        'test/fixtures/does_not_exist.pdf',
      ]) {
        await expectLater(
          () => backend.open(path),
          throwsA(
            isA<PdfOpenException>().having(
              (e) => e.reason,
              'reason',
              PdfOpenFailureReason.invalidFile,
            ),
          ),
          reason: 'Expected invalidFile for $path',
        );
      }
    },
  );

  test(
    'reads page 250 of large_300_pages.pdf accurately with zero leaks',
    () async {
      final handle = await backend.open('test/fixtures/large_300_pages.pdf');
      try {
        expect(handle.pageCount, 300);
        final p250Lines = await handle.loadTextLines(249);
        final p250 = DocumentText.fromLines(pageIndex: 249, lines: p250Lines);
        expect(p250.status, PageTextStatus.nativeText);
        expect(p250.paragraphs.length, 3);
        expect(
          p250.paragraphs.last.text,
          contains('Page 250 benchmark paragraph'),
        );
        expect(
          DocumentText.matchesQuery(await handle.loadPlainText(249), 'الفصل'),
          isTrue,
        );
      } finally {
        await handle.close();
      }
    },
  );
}
