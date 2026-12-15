import 'dart:ui' show Rect;

import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/session/pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'FakePdfBackend handles open, text loading, errors, and handle counts',
    () async {
      final backend = FakePdfBackend();
      backend.registerPath(
        '/sample.pdf',
        const FakePdfDocumentData(
          pages: <List<TextLine>>[
            <TextLine>[
              TextLine(
                text: 'Page 1 line',
                bounds: Rect.fromLTRB(50, 50, 300, 66),
              ),
            ],
            <TextLine>[],
          ],
        ),
      );
      backend.registerPath(
        '/locked.pdf',
        const FakePdfDocumentData(
          password: 'secret',
          pages: <List<TextLine>>[
            <TextLine>[
              TextLine(
                text: 'Secret text',
                bounds: Rect.fromLTRB(50, 50, 300, 66),
              ),
            ],
          ],
        ),
      );
      backend.registerPath(
        '/corrupt.pdf',
        const FakePdfDocumentData(pages: <List<TextLine>>[], isCorrupt: true),
      );
      backend.registerPath(
        '/zero.pdf',
        const FakePdfDocumentData(pages: <List<TextLine>>[]),
      );

      expect(backend.openHandleCount, 0);

      final handle = await backend.open('/sample.pdf');
      expect(backend.openHandleCount, 1);
      expect(handle.pageCount, 2);
      expect((await handle.loadTextLines(0)).single.text, 'Page 1 line');
      expect(await handle.loadPlainText(0), 'Page 1 line');
      expect(await handle.loadTextLines(1), isEmpty);

      // Idempotent close decrements openHandleCount once.
      await handle.close();
      await handle.close();
      expect(handle.isClosed, isTrue);
      expect(backend.openHandleCount, 0);
      await expectLater(() => handle.loadTextLines(0), throwsStateError);

      // Encrypted: passwordRequired -> wrongPassword -> success
      await expectLater(
        () => backend.open('/locked.pdf'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.reason,
            'reason',
            PdfOpenFailureReason.passwordRequired,
          ),
        ),
      );
      await expectLater(
        () => backend.open('/locked.pdf', password: 'nope'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.reason,
            'reason',
            PdfOpenFailureReason.wrongPassword,
          ),
        ),
      );
      final unlocked = await backend.open('/locked.pdf', password: 'secret');
      expect(unlocked.pageCount, 1);
      await unlocked.close();

      // Corrupt & 0-page -> invalidFile
      await expectLater(
        () => backend.open('/corrupt.pdf'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.reason,
            'reason',
            PdfOpenFailureReason.invalidFile,
          ),
        ),
      );
      await expectLater(
        () => backend.open('/zero.pdf'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.reason,
            'reason',
            PdfOpenFailureReason.invalidFile,
          ),
        ),
      );
      expect(backend.openHandleCount, 0);
    },
  );
}
