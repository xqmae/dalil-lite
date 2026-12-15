import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect, TextDirection;

import 'package:dalil_lite/library/credential_store.dart';
import 'package:dalil_lite/library/document_library.dart';
import 'package:dalil_lite/library/library_models.dart';
import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory rootDir;
  late Directory stagingDir;
  late FakePdfBackend pdfBackend;
  late FakeCredentialStore credStore;
  late DateTime fakeNow;
  late DocumentLibrary library;

  DateTime tickClock() {
    fakeNow = fakeNow.add(const Duration(seconds: 5));
    return fakeNow;
  }

  Future<File> writeSourceFile(String name, List<int> bytes) async {
    final file = File(p.join(stagingDir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  setUp(() async {
    rootDir = await Directory.systemTemp.createTemp('dalil_lib_root_');
    stagingDir = await Directory.systemTemp.createTemp('dalil_lib_src_');
    pdfBackend = FakePdfBackend();
    credStore = FakeCredentialStore();
    fakeNow = DateTime.utc(2026, 12, 15, 8, 0, 0);
    library = await DocumentLibrary.open(
      rootDir: rootDir,
      pdfBackend: pdfBackend,
      credentialStore: credStore,
      maxImportBytes: 1024,
      clock: tickClock,
    );
  });

  tearDown(() async {
    if (!library.isClosed) {
      await library.close();
    }
    expect(pdfBackend.openHandleCount, 0);
    if (await rootDir.exists()) {
      await rootDir.delete(recursive: true);
    }
    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }
  });

  test(
    'seeds app_settings, clamps fontSizePt, and persists across reopen',
    () async {
      final initial = await library.getSettings();
      expect(initial.localeCode, isNull);
      expect(initial.themeMode, AppThemeMode.system);
      expect(initial.highContrast, isFalse);
      expect(initial.fontSizePt, 18.0);
      expect(initial.autoOcrEmptyPages, isFalse);
      expect(initial.hasCompletedOnboarding, isFalse);

      final updated = await library.updateSettings(
        initial.copyWith(
          localeCode: () => 'ar',
          themeMode: AppThemeMode.dark,
          highContrast: true,
          fontSizePt: 99.0, // clamped to 32.0
          autoOcrEmptyPages: true,
          hasCompletedOnboarding: true,
        ),
      );
      expect(updated.fontSizePt, 32.0);

      await expectLater(
        () => library.updateSettings(updated.copyWith(localeCode: () => 'fr')),
        throwsArgumentError,
      );

      await library.close();
      library = await DocumentLibrary.open(
        rootDir: rootDir,
        pdfBackend: pdfBackend,
        credentialStore: credStore,
        maxImportBytes: 1024,
        clock: tickClock,
      );

      final reloaded = await library.getSettings();
      expect(reloaded, equals(updated));
    },
  );

  test('sweeps stray pdfs/*.tmp files on startup', () async {
    await library.close();
    final stray = File(p.join(rootDir.path, 'pdfs', 'interrupted.pdf.tmp'));
    await stray.writeAsBytes(utf8.encode('partial'), flush: true);
    expect(await stray.exists(), isTrue);

    library = await DocumentLibrary.open(
      rootDir: rootDir,
      pdfBackend: pdfBackend,
      credentialStore: credStore,
      clock: tickClock,
    );
    expect(await stray.exists(), isFalse);
  });

  test('batch import deduplicates by content, rejects oversized/corrupt with zero strays, and self-heals', () async {
    final validBytes = utf8.encode('%PDF-valid-one');
    final corruptBytes = utf8.encode('%PDF-corrupt');
    final zeroPageBytes = utf8.encode('%PDF-zero-pages');
    final oversizedBytes = List<int>.filled(2048, 0x41);

    pdfBackend.registerBytes(
      validBytes,
      const FakePdfDocumentData(
        pages: <List<TextLine>>[
          <TextLine>[
            TextLine(text: 'Hello', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
          <TextLine>[
            TextLine(text: 'Page 2', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
        ],
      ),
    );
    pdfBackend.registerBytes(
      corruptBytes,
      const FakePdfDocumentData(pages: <List<TextLine>>[], isCorrupt: true),
    );
    pdfBackend.registerBytes(
      zeroPageBytes,
      const FakePdfDocumentData(pages: <List<TextLine>>[]),
    );

    final fValid1 = await writeSourceFile('Biology_Notes.pdf', validBytes);
    final fValidDup = await writeSourceFile('Copy_Of_Biology.pdf', validBytes);
    final fCorrupt = await writeSourceFile('broken.pdf', corruptBytes);
    final fZero = await writeSourceFile('empty.pdf', zeroPageBytes);
    final fOversized = await writeSourceFile('huge.pdf', oversizedBytes);

    final batch = await library.importFiles(<String>[
      fValid1.path,
      fValidDup.path,
      fCorrupt.path,
      fZero.path,
      fOversized.path,
      p.join(stagingDir.path, 'missing.pdf'),
    ]);

    expect(batch.importedCount, 1);
    expect(batch.duplicateCount, 1);
    expect(batch.failedCount, 4);
    expect(batch.items[0].document!.displayName, 'Biology_Notes');
    expect(batch.items[0].document!.pageCount, 2);
    expect(batch.items[1].document!.id, batch.items[0].document!.id);
    expect(batch.items[1].selfHealed, isFalse);
    expect(batch.items[4].failureReason, ImportFailureReason.tooLarge);

    // Zero stray files on disk: only the 1 valid PDF exists inside pdfs/.
    final storedFiles = await library.pdfsDir.list().toList();
    expect(storedFiles, hasLength(1));

    // Add a bookmark and reading position, then delete the local PDF externally.
    final docId = batch.items[0].document!.id;
    final session = await library.openDocument(docId);
    session.goToPage(1);
    await session.addBookmark(pageIndex: 1, label: 'Exam summary');
    await session.close();

    final localPdf = File(library.pdfPathFor(docId));
    await localPdf.delete();
    await expectLater(
      () => library.openDocument(docId),
      throwsA(isA<MissingDocumentFileException>()),
    );

    // Re-importing the same bytes self-heals the missing PDF copy while
    // preserving existing bookmarks and reading position.
    final healResult = await library.importFiles(<String>[fValidDup.path]);
    expect(healResult.duplicateCount, 1);
    expect(healResult.items.single.selfHealed, isTrue);
    expect(await localPdf.exists(), isTrue);

    final healedSession = await library.openDocument(docId);
    expect(healedSession.currentPageIndex, 1);
    final bookmarks = await healedSession.listBookmarks();
    expect(bookmarks.single.label, 'Exam summary');
    await healedSession.close();
  });

  test(
    'supports ordering, Arabic-normalized library filtering, and rename rules',
    () async {
      final bytesA = utf8.encode('%PDF-arabic-book');
      final bytesB = utf8.encode('%PDF-english-book');
      pdfBackend.registerBytes(
        bytesA,
        const FakePdfDocumentData(
          pages: <List<TextLine>>[
            <TextLine>[
              TextLine(text: 'A', bounds: Rect.fromLTRB(50, 50, 100, 66)),
            ],
          ],
        ),
      );
      pdfBackend.registerBytes(
        bytesB,
        const FakePdfDocumentData(
          pages: <List<TextLine>>[
            <TextLine>[
              TextLine(text: 'B', bounds: Rect.fromLTRB(50, 50, 100, 66)),
            ],
          ],
        ),
      );

      final fA = await writeSourceFile('الإِسْلَامُ_وَالْعِـلْمُ.pdf', bytesA);
      final fB = await writeSourceFile('Physics.pdf', bytesB);

      final resA = (await library.importFiles(<String>[fA.path])).items.single;
      final resB = (await library.importFiles(<String>[fB.path])).items.single;

      // Most recently added first -> B then A.
      var docs = await library.listDocuments();
      expect(
        docs.map((d) => d.id),
        equals(<String>[resB.document!.id, resA.document!.id]),
      );

      // Opening A moves it to the top via last_opened_at.
      final sA = await library.openDocument(resA.document!.id);
      await sA.close();
      docs = await library.listDocuments();
      expect(
        docs.map((d) => d.id),
        equals(<String>[resA.document!.id, resB.document!.id]),
      );

      // Arabic-normalized library filter matches stripped tashkil/Alef/Tatweel.
      final filtered = await library.listDocuments(query: 'الاسلام');
      expect(filtered.map((d) => d.id), equals(<String>[resA.document!.id]));

      // Rename rejects blank names and allows duplicate display titles across docs.
      await expectLater(
        () => library.renameDocument(resB.document!.id, '   '),
        throwsArgumentError,
      );
      await library.renameDocument(resA.document!.id, 'Shared Title');
      await library.renameDocument(resB.document!.id, 'Shared Title');
      final renamed = await library.listDocuments(query: 'shared');
      expect(renamed, hasLength(2));
    },
  );

  test('keystore read failure falls back to passwordRequired instead of crashing', () async {
    final lockedBytes = utf8.encode('%PDF-encrypted-keystore-test');
    pdfBackend.registerBytes(
      lockedBytes,
      const FakePdfDocumentData(
        password: 'pw',
        pages: <List<TextLine>>[
          <TextLine>[
            TextLine(text: 'Protected', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
        ],
      ),
    );
    final f = await writeSourceFile('secret.pdf', lockedBytes);
    final imported = (await library.importFiles(<String>[f.path])).items.single;
    final docId = imported.document!.id;
    expect(imported.document!.pageCount, isNull);

    // Save password via persistent open.
    final s1 = await library.openDocument(
      docId,
      password: 'pw',
      rememberPassword: true,
    );
    await s1.close();
    expect(credStore.entries[docId], 'pw');

    // Simulate OS keystore failure -> falls back cleanly to passwordRequired.
    credStore.throwOnRead = true;
    await expectLater(
      () => library.openDocument(docId),
      throwsA(
        isA<PdfOpenException>().having(
          (e) => e.reason,
          'reason',
          PdfOpenFailureReason.passwordRequired,
        ),
      ),
    );

    // Simulate corrupted/stale saved password -> falls back to passwordRequired
    // and clears the stale entry without blaming the user.
    credStore.throwOnRead = false;
    await credStore.writePassword(docId, 'corrupted-stale-pw');
    await expectLater(
      () => library.openDocument(docId),
      throwsA(
        isA<PdfOpenException>().having(
          (e) => e.reason,
          'reason',
          PdfOpenFailureReason.passwordRequired,
        ),
      ),
    );
    expect(credStore.entries.containsKey(docId), isFalse);

    // Simulate keystore write failure -> closes PDF handle without leaking.
    credStore.throwOnWrite = true;
    await expectLater(
      () => library.openDocument(docId, password: 'pw', rememberPassword: true),
      throwsA(isA<StateError>()),
    );
    expect(pdfBackend.openHandleCount, 0);
    expect(library.activeSessionCount, 0);
  });

  test('deleteDocument closes active sessions first and cascades all child rows, file, and password', () async {
    final bytes = utf8.encode('%PDF-cascade-delete');
    pdfBackend.registerBytes(
      bytes,
      const FakePdfDocumentData(
        password: 'pw',
        pages: <List<TextLine>>[
          <TextLine>[
            TextLine(text: 'Page 1', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
        ],
      ),
    );
    final f = await writeSourceFile('cascade.pdf', bytes);
    final docId = (await library.importFiles(<String>[f.path]))
        .items
        .single
        .document!
        .id;

    final openSession = await library.openDocument(
      docId,
      password: 'pw',
      rememberPassword: true,
    );
    openSession.goToPage(0);
    await openSession.flushReadingPosition();
    await openSession.addBookmark(pageIndex: 0, label: 'Keep');
    await openSession.saveOcrOutcome(
      pageIndex: 0,
      status: PageTextStatus.ocrSuccess,
      paragraphs: const <Paragraph>[
        Paragraph(text: 'OCR text', direction: TextDirection.ltr),
      ],
    );

    expect(library.activeSessionCount, 1);
    expect(pdfBackend.openHandleCount, 1);

    // Delete while session is still open -> closes session first, then cascades.
    await library.deleteDocument(docId);

    expect(openSession.isClosed, isTrue);
    expect(library.activeSessionCount, 0);
    expect(pdfBackend.openHandleCount, 0);
    expect(await File(library.pdfPathFor(docId)).exists(), isFalse);
    expect(credStore.entries.containsKey(docId), isFalse);
    expect(await library.getDocument(docId), isNull);

    // Verify SQLite ON DELETE CASCADE removed child rows directly.
    await library.close();
    final db = await databaseFactoryFfi.openDatabase(
      p.join(rootDir.path, 'dalil_lite.db'),
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      for (final table in const [
        'library_documents',
        'reading_positions',
        'bookmarks',
        'ocr_pages',
      ]) {
        final rows = await db.rawQuery('SELECT COUNT(*) FROM $table');
        final count = (rows.first.values.first as num).toInt();
        expect(count, 0, reason: 'Expected 0 rows in $table after cascade');
      }
    } finally {
      await db.close();
    }
  });
}
