@Tags(['native'])
library;

import 'dart:io';

import 'package:dalil_lite/smoke_sample_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  late Directory cacheDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheDir = await Directory.systemTemp.createTemp('dalil_pdfrx_cache_');
    Pdfrx.cacheDirectoryPath = cacheDir.path;
    await pdfrxFlutterInitialize();
  });

  tearDownAll(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test(
    'pdfrx opens minimal sample PDF from memory and reports 1 page',
    () async {
      final document = await PdfDocument.openData(
        buildMinimalSamplePdfBytes(),
        sourceName: 'smoke-sample-memory.pdf',
      );
      try {
        expect(document.pages.length, 1);
      } finally {
        await document.dispose();
      }
    },
  );

  test('pdfrx opens minimal sample PDF from disk and reports 1 page', () async {
    final tempDir = await Directory.systemTemp.createTemp('dalil_pdfrx_file_');
    try {
      final pdfFile = File(
        '${tempDir.path}${Platform.pathSeparator}sample.pdf',
      );
      await pdfFile.writeAsBytes(buildMinimalSamplePdfBytes(), flush: true);

      final document = await PdfDocument.openFile(pdfFile.path);
      try {
        expect(document.pages.length, 1);
      } finally {
        await document.dispose();
      }
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
