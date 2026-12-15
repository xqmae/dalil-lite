import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect, TextDirection;

import 'package:dalil_lite/library/credential_store.dart';
import 'package:dalil_lite/library/document_library.dart';
import 'package:dalil_lite/session/document_session.dart';
import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory rootDir;
  late Directory srcDir;
  late FakePdfBackend pdfBackend;
  late FakeCredentialStore credStore;
  late DocumentLibrary library;

  Future<String> importFakePdf(String name, FakePdfDocumentData data) async {
    final bytes = utf8.encode(
      '%PDF-$name-${data.pages.length}-${data.password}',
    );
    pdfBackend.registerBytes(bytes, data);
    final file = File(p.join(srcDir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    final result = await library.importFiles(<String>[file.path]);
    return result.items.single.document!.id;
  }

  Future<Map<String, int>> inspectDerivedRowCounts(String docId) async {
    final db = await databaseFactoryFfi.openDatabase(
      p.join(rootDir.path, 'dalil_lite.db'),
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      final counts = <String, int>{};
      for (final table in const [
        'reading_positions',
        'bookmarks',
        'ocr_pages',
      ]) {
        final rows = await db.rawQuery(
          'SELECT COUNT(*) FROM $table WHERE document_id = ?',
          <Object?>[docId],
        );
        counts[table] = (rows.first.values.first as num).toInt();
      }
      return counts;
    } finally {
      await db.close();
    }
  }

  setUp(() async {
    rootDir = await Directory.systemTemp.createTemp('dalil_sess_root_');
    srcDir = await Directory.systemTemp.createTemp('dalil_sess_src_');
    pdfBackend = FakePdfBackend();
    credStore = FakeCredentialStore();
    library = await DocumentLibrary.open(
      rootDir: rootDir,
      pdfBackend: pdfBackend,
      credentialStore: credStore,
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
    if (await srcDir.exists()) {
      await srcDir.delete(recursive: true);
    }
  });

  test('persistent session debounces/flushes reading position, clamps out-of-range resume, and persists bookmarks', () async {
    final docId = await importFakePdf(
      'book.pdf',
      const FakePdfDocumentData(
        pages: <List<TextLine>>[
          <TextLine>[
            TextLine(text: 'Page 1', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
          <TextLine>[
            TextLine(text: 'Page 2', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
          <TextLine>[
            TextLine(text: 'Page 3', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
        ],
      ),
    );

    final session = await library.openDocument(
      docId,
      positionFlushDebounce: const Duration(milliseconds: 50),
    );
    expect(session.persistenceMode, PersistenceMode.persistent);
    expect(session.currentPageIndex, 0);

    // Quick navigation + immediate flush (simulating instant app exit).
    session.goToPage(2);
    await session.flushReadingPosition();

    // Multiple bookmarks per page, blank label -> "Page X", UUIDv4 format, rename & delete.
    final b1 = await session.addBookmark(pageIndex: 2, label: '   ');
    final b2 = await session.addBookmark(pageIndex: 2, label: 'Chapter end');
    expect(b1.label, 'Page 3');
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(b1.id),
      isTrue,
    );
    await expectLater(
      () => session.renameBookmark(b1.id, ' '),
      throwsArgumentError,
    );
    await session.renameBookmark(b1.id, 'Key formula');
    await session.deleteBookmark(b2.id);
    await session.close();

    // Reopen resumes at exact page 2 and preserves bookmark.
    final reopened = await library.openDocument(docId);
    expect(reopened.currentPageIndex, 2);
    final bookmarks = await reopened.listBookmarks();
    expect(bookmarks, hasLength(1));
    expect(bookmarks.single.label, 'Key formula');
    await reopened.close();

    // Corrupt/overshoot persisted page_index clamps safely to 0..pageCount - 1.
    await library.close();
    final db = await databaseFactoryFfi.openDatabase(
      p.join(rootDir.path, 'dalil_lite.db'),
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.update(
      'reading_positions',
      <String, Object?>{'page_index': 99},
      where: 'document_id = ?',
      whereArgs: <Object?>[docId],
    );
    await db.close();

    library = await DocumentLibrary.open(
      rootDir: rootDir,
      pdfBackend: pdfBackend,
      credentialStore: credStore,
    );
    final clamped = await library.openDocument(docId);
    expect(clamped.currentPageIndex, 2);
    await clamped.close();
  });

  test(
    'ephemeral encrypted session writes zero derived bytes to disk',
    () async {
      final docId = await importFakePdf(
        'private.pdf',
        const FakePdfDocumentData(
          password: 'pw',
          pages: <List<TextLine>>[
            <TextLine>[
              TextLine(
                text: 'Secret p1',
                bounds: Rect.fromLTRB(50, 50, 200, 66),
              ),
            ],
            <TextLine>[],
          ],
        ),
      );

      final session = await library.openDocument(
        docId,
        password: 'pw',
        rememberPassword: false,
      );
      expect(session.persistenceMode, PersistenceMode.ephemeral);
      expect(session.isEncrypted, isTrue);

      session.goToPage(1);
      await session.flushReadingPosition();
      await session.addBookmark(pageIndex: 1, label: 'Temp note');
      await session.saveOcrOutcome(
        pageIndex: 1,
        status: PageTextStatus.ocrSuccess,
        paragraphs: const <Paragraph>[
          Paragraph(text: 'In-memory OCR text', direction: TextDirection.ltr),
        ],
      );

      // Readable and searchable during the active ephemeral visit.
      expect((await session.listBookmarks()).single.label, 'Temp note');
      final ocrPage = await session.loadPage(1);
      expect(ocrPage.status, PageTextStatus.ocrSuccess);
      final search = await session.searchDocument('in-memory');
      expect(search.hits, hasLength(1));

      await session.close();

      // Verify ZERO derived bytes touched disk: page_count still NULL, 0 child rows.
      final storedDoc = await library.getDocument(docId);
      expect(storedDoc!.pageCount, isNull);
      expect(credStore.entries.containsKey(docId), isFalse);
      final counts = await inspectDerivedRowCounts(docId);
      expect(
        counts,
        equals(<String, int>{
          'reading_positions': 0,
          'bookmarks': 0,
          'ocr_pages': 0,
        }),
      );

      // Reopening starts fresh at page 0 with zero bookmarks or OCR cache.
      final nextVisit = await library.openDocument(
        docId,
        password: 'pw',
        rememberPassword: false,
      );
      expect(nextVisit.currentPageIndex, 0);
      expect(await nextVisit.listBookmarks(), isEmpty);
      expect((await nextVisit.loadPage(1)).status, PageTextStatus.noText);
      await nextVisit.close();
    },
  );

  test('forgetSavedPassword wipes disk state immediately while keeping open session usable in memory', () async {
    final docId = await importFakePdf(
      'remembered.pdf',
      const FakePdfDocumentData(
        password: 'pw',
        pages: <List<TextLine>>[
          <TextLine>[
            TextLine(text: 'First', bounds: Rect.fromLTRB(50, 50, 200, 66)),
          ],
          <TextLine>[],
        ],
      ),
    );

    // Unlock with Remember Password ON -> persistent.
    final s1 = await library.openDocument(
      docId,
      password: 'pw',
      rememberPassword: true,
    );
    expect(s1.persistenceMode, PersistenceMode.persistent);
    s1.goToPage(1);
    await s1.flushReadingPosition();
    await s1.addBookmark(pageIndex: 1, label: 'Persisted mark');
    await s1.saveOcrOutcome(
      pageIndex: 1,
      status: PageTextStatus.ocrSuccess,
      paragraphs: const <Paragraph>[
        Paragraph(text: 'Persisted OCR', direction: TextDirection.ltr),
      ],
    );
    await s1.close();

    // Reopen using saved password (no password param needed).
    final s2 = await library.openDocument(docId);
    expect(s2.persistenceMode, PersistenceMode.persistent);
    expect(s2.currentPageIndex, 1);

    // Trigger "Forget saved password" mid-session.
    await s2.forgetSavedPassword();
    expect(s2.persistenceMode, PersistenceMode.ephemeral);
    expect(s2.document.pageCount, isNull);

    // Disk & keystore wiped immediately.
    expect(credStore.entries.containsKey(docId), isFalse);
    expect((await library.getDocument(docId))!.pageCount, isNull);
    final counts = await inspectDerivedRowCounts(docId);
    expect(
      counts,
      equals(<String, int>{
        'reading_positions': 0,
        'bookmarks': 0,
        'ocr_pages': 0,
      }),
    );

    // Active session retains its current page, bookmarks, and OCR in memory until close!
    expect(s2.currentPageIndex, 1);
    expect((await s2.listBookmarks()).single.label, 'Persisted mark');
    expect((await s2.loadPage(1)).status, PageTextStatus.ocrSuccess);

    // Further navigation/edits while ephemeral never write back to disk.
    s2.goToPage(0);
    await s2.flushReadingPosition();
    await s2.addBookmark(pageIndex: 0, label: 'Post-forget ephemeral');
    await s2.close();

    final countsAfterClose = await inspectDerivedRowCounts(docId);
    expect(
      countsAfterClose,
      equals(<String, int>{
        'reading_positions': 0,
        'bookmarks': 0,
        'ocr_pages': 0,
      }),
    );

    // Opening without password now requires password again.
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
  });

  test('whole-document search spans native + cached OCR, tracks skipped scanned pages, supports revert & cancel', () async {
    final docId = await importFakePdf(
      'search_mix.pdf',
      const FakePdfDocumentData(
        pages: <List<TextLine>>[
          <TextLine>[
            TextLine(
              text: 'دَلِيلُ القِرَاءَةِ بِالتَّشْكِيلِ',
              bounds: Rect.fromLTRB(50, 60, 400, 86),
            ),
          ],
          <TextLine>[], // Scanned page 1 (will receive OCR)
          <TextLine>[], // Scanned page 2 (remains un-OCR'd -> skipped)
          <TextLine>[], // Scanned page 3 (cached ocrFailed -> still skipped)
        ],
      ),
    );

    final session = await library.openDocument(docId);
    await session.saveOcrOutcome(
      pageIndex: 1,
      status: PageTextStatus.ocrSuccess,
      paragraphs: const <Paragraph>[
        Paragraph(
          text: 'صَفْحَةُ التَّشْكِيلِ المَمْسُوحَةُ',
          direction: TextDirection.rtl,
        ),
      ],
    );
    await session.saveOcrOutcome(
      pageIndex: 3,
      status: PageTextStatus.ocrFailed,
      paragraphs: const <Paragraph>[],
    );

    // Blank scanned page with ocrFailed surfaces ocrFailed (prevents Auto-OCR loop).
    expect((await session.loadPage(3)).status, PageTextStatus.ocrFailed);

    // Whole-document search matches normalized Arabic across page 0 (native) and page 1 (cached OCR),
    // and reports 2 skipped scanned pages (pages 2 and 3).
    final result = await session.searchDocument('التشكيل');
    expect(result.cancelled, isFalse);
    expect(result.skippedScannedPages, 2);
    expect(result.hits, hasLength(2));
    expect(result.hits[0].pageIndex, 0);
    expect(result.hits[1].pageIndex, 1);

    // Reverting page 1 OCR removes it from search and returns page 1 to noText.
    await session.revertOcrOutcome(1);
    expect((await session.loadPage(1)).status, PageTextStatus.noText);
    final afterRevert = await session.searchDocument('التشكيل');
    expect(afterRevert.hits, hasLength(1));
    expect(afterRevert.skippedScannedPages, 3);

    // Cancellation stops cleanly.
    final token = SearchCancellationToken()..cancel();
    final cancelled = await session.searchDocument(
      'التشكيل',
      cancelToken: token,
    );
    expect(cancelled.cancelled, isTrue);
    expect(cancelled.hits, isEmpty);

    await session.close();
  });
}
