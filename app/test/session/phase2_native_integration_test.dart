@Tags(['native'])
library;

import 'dart:io';

import 'package:dalil_lite/library/credential_store.dart';
import 'package:dalil_lite/library/document_library.dart';
import 'package:dalil_lite/session/document_session.dart';
import 'package:dalil_lite/session/pdfrx_pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  late Directory cacheDir;
  late Directory rootDir;
  late PdfrxPdfBackend pdfBackend;
  late FakeCredentialStore credStore;
  late DocumentLibrary library;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheDir = await Directory.systemTemp.createTemp('dalil_p2_cache_');
    Pdfrx.cacheDirectoryPath = cacheDir.path;
    await pdfrxFlutterInitialize();
  });

  setUp(() async {
    rootDir = await Directory.systemTemp.createTemp('dalil_p2_lib_');
    pdfBackend = PdfrxPdfBackend();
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
  });

  tearDownAll(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('end-to-end Phase 2 integration on real synthetic fixtures (import, resume, search, encrypted, close-before-delete)', () async {
    final batch = await library.importFiles(const <String>[
      'test/fixtures/english.pdf',
      'test/fixtures/arabic_tashkil.pdf',
      'test/fixtures/encrypted.pdf',
      'test/fixtures/scanned_arabic.pdf',
      'test/fixtures/large_300_pages.pdf',
      'test/fixtures/corrupt.pdf',
      'test/fixtures/zero_pages.pdf',
    ]);

    expect(batch.importedCount, 5);
    expect(batch.failedCount, 2);

    final encryptedDoc = batch.items[2].document!;
    final scannedDoc = batch.items[3].document!;
    final largeDoc = batch.items[4].document!;

    expect(encryptedDoc.pageCount, isNull);
    expect(largeDoc.pageCount, 300);

    // 1. 300-page PDF: jump to page 250, flush, resume, bookmark, whole-doc Arabic & English search.
    final largeSession = await library.openDocument(largeDoc.id);
    largeSession.goToPage(249);
    await largeSession.flushReadingPosition();
    await largeSession.addBookmark(pageIndex: 249, label: 'Chapter 250');

    final arHits = await largeSession.searchDocument('الفصل');
    expect(arHits.hits.any((h) => h.pageIndex == 249), isTrue);

    final enHits = await largeSession.searchDocument('benchmark paragraph');
    expect(enHits.hits.any((h) => h.pageIndex == 249), isTrue);
    await largeSession.close();

    final resumed = await library.openDocument(largeDoc.id);
    expect(resumed.currentPageIndex, 249);
    expect((await resumed.listBookmarks()).single.label, 'Chapter 250');

    // Close-before-delete on Windows while PDFium handle is STILL OPEN!
    await library.deleteDocument(largeDoc.id);
    expect(resumed.isClosed, isTrue);
    expect(await File(library.pdfPathFor(largeDoc.id)).exists(), isFalse);

    // 2. Scanned PDF -> noText, search counts 1 skipped scanned page.
    final scanSession = await library.openDocument(scannedDoc.id);
    expect((await scanSession.loadPage(0)).status, PageTextStatus.noText);
    final scanSearch = await scanSession.searchDocument('anything');
    expect(scanSearch.skippedScannedPages, 1);
    await scanSession.close();

    // 3. Encrypted PDF: ephemeral -> persistent -> forgetSavedPassword.
    final eph = await library.openDocument(
      encryptedDoc.id,
      password: 'dalil-test-pass',
      rememberPassword: false,
    );
    expect(eph.persistenceMode, PersistenceMode.ephemeral);
    await eph.addBookmark(pageIndex: 0, label: 'Ephemeral');
    await eph.close();
    expect((await library.getDocument(encryptedDoc.id))!.pageCount, isNull);

    final pers = await library.openDocument(
      encryptedDoc.id,
      password: 'dalil-test-pass',
      rememberPassword: true,
    );
    expect(pers.persistenceMode, PersistenceMode.persistent);
    expect((await library.getDocument(encryptedDoc.id))!.pageCount, 1);
    await pers.forgetSavedPassword();
    expect(pers.persistenceMode, PersistenceMode.ephemeral);
    expect((await library.getDocument(encryptedDoc.id))!.pageCount, isNull);
    await pers.close();
  });
}
