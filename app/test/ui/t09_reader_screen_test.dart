import 'dart:io';

import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:dalil_lite/ui/app.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui_test_harness.dart';

Future<void> _settleIo(WidgetTester tester) => settleIo(tester);

void main() {
  testWidgets(
    'T-09: Reader has top-bar-only controls, per-paragraph BiDi isolation, bound focus shift, Go to page, Copy text, and live Settings return',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: true),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      String? copiedClipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            copiedClipboard = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final docFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'Mixed.pdf',
          'mixed-3-pages',
          data: const FakePdfDocumentData(
            pages: <List<TextLine>>[
              <TextLine>[
                TextLine(
                  text: 'English opening paragraph.',
                  bounds: Rect.fromLTRB(50, 50, 300, 68),
                ),
                TextLine(
                  text: 'الْفَقْرَةُ الْعَرَبِيَّةُ بِالتَّشْكِيلِ.',
                  bounds: Rect.fromLTRB(50, 120, 300, 138),
                ),
              ],
              // Page 2: empty/scanned page
              <TextLine>[],
              // Page 3: final page
              <TextLine>[
                TextLine(
                  text: 'Final page conclusion.',
                  bounds: Rect.fromLTRB(50, 50, 300, 68),
                ),
              ],
            ],
          ),
        ),
      ))!;

      final doc = (await tester.runAsync(
        () async =>
            (await harness.library.importFiles(<String>[docFile.path]))
                .items
                .single
                .document!,
      ))!;
      await tester.runAsync(harness.controller.refreshDocuments);

      await tester.pumpWidget(
        DalilLiteApp(
          controller: harness.controller,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      // Open document.
      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);

      // Zero bottom navigation bar.
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(find.byType(BottomAppBar), findsNothing);

      // Gate 1 read-only multiline TextFields with isolated per-paragraph Directionality.
      final p0Field = tester.widget<TextField>(
        find.byKey(const Key('reader_paragraph_field_0')),
      );
      expect(p0Field.readOnly, isTrue);
      expect(p0Field.maxLines, isNull);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('reader_paragraph_field_0'))),
        ),
        TextDirection.ltr,
      );
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('reader_paragraph_field_1'))),
        ),
        TextDirection.rtl,
      );

      // Copy page text works on page 1.
      await tester.tap(find.byKey(const Key('reader_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader_menu_copy')));
      await _settleIo(tester);
      expect(copiedClipboard, contains('English opening paragraph.'));
      expect(
        copiedClipboard,
        contains(
          DocumentText.normalizeDisplayText('الْفَقْرَةُ الْعَرَبِيَّةُ'),
        ),
      );
      expect(harness.announcer.latestMessage, 'Copied to clipboard');

      // Navigate Next -> Page 2 (empty) -> Next -> Page 3 (last page shifts focus to Previous!).
      await tester.tap(find.byKey(const Key('reader_next_button')));
      await _settleIo(tester);
      expect(
        find.byKey(const Key('reader_empty_page_message')),
        findsOneWidget,
      );
      expect(find.text('This page has no text.'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'reader_next');

      // Copy page text is disabled on empty page 2.
      await tester.tap(find.byKey(const Key('reader_more_menu')));
      await tester.pumpAndSettle();
      final copyItem = tester.widget<PopupMenuItem>(
        find.byKey(const Key('reader_menu_copy')),
      );
      expect(copyItem.enabled, isFalse);
      // Dismiss popup menu.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // Next to page 3 (last page) -> focus shifts to Previous button!
      await tester.tap(find.byKey(const Key('reader_next_button')));
      await _settleIo(tester);
      expect(find.text('Page 3 of 3'), findsOneWidget);
      expect(harness.announcer.latestMessage, contains('Last page'));
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'reader_prev');

      // Go to page dialog rejects out-of-range, then jumps to page 1 and focuses content.
      await tester.tap(find.byKey(const Key('reader_page_indicator')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('go_to_page_field')), '99');
      await tester.tap(find.byKey(const Key('go_to_page_submit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('between 1 and 3'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('go_to_page_field')), '1');
      await tester.tap(find.byKey(const Key('go_to_page_submit')));
      await _settleIo(tester);
      expect(find.text('Page 1 of 3'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'reader_content');

      // Open Settings from Reader, switch language to Arabic & bump font size to 26pt,
      // then return -> resumes exact page 1 with updated font size and English paragraph still LTR!
      await tester.tap(find.byKey(const Key('reader_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader_menu_settings')));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await harness.controller.setLocaleCode('ar');
        await harness.controller.setFontSizePt(26.0);
      });
      await tester.pumpAndSettle();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      final updatedP0 = tester.widget<TextField>(
        find.byKey(const Key('reader_paragraph_field_0')),
      );
      expect(updatedP0.style?.fontSize, 26.0);
      // App is Arabic RTL, yet English paragraph remains strictly LTR!
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('reader_paragraph_field_0'))),
        ),
        TextDirection.ltr,
      );
    },
  );

  testWidgets(
    'T-09: Encrypted PDF password prompt (ephemeral vs persistent + Forget saved password) and missing-file dialog',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: true),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      final secretFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'Secret.pdf',
          'secret-enc',
          data: const FakePdfDocumentData(
            password: 'correct',
            pages: <List<TextLine>>[
              <TextLine>[
                TextLine(
                  text: 'Confidential page 1',
                  bounds: Rect.fromLTRB(50, 50, 260, 68),
                ),
              ],
              <TextLine>[
                TextLine(
                  text: 'Confidential page 2',
                  bounds: Rect.fromLTRB(50, 50, 260, 68),
                ),
              ],
            ],
          ),
        ),
      ))!;

      final doc = (await tester.runAsync(
        () async =>
            (await harness.library.importFiles(<String>[secretFile.path]))
                .items
                .single
                .document!,
      ))!;
      await tester.runAsync(harness.controller.refreshDocuments);

      await tester.pumpWidget(
        DalilLiteApp(
          controller: harness.controller,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      // Encrypted doc shows "Page count unknown" before persistent unlock.
      expect(find.textContaining('Page count unknown'), findsOneWidget);

      // Tap to open -> password prompt appears. Wrong password re-prompts.
      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);

      await tester.enterText(
        find.byKey(const Key('pdf_password_field')),
        'wrong',
      );
      await tester.tap(find.byKey(const Key('pdf_password_submit')));
      await _settleIo(tester);
      expect(
        find.text('Incorrect password. Please try again.'),
        findsOneWidget,
      );

      // Correct password with Remember password OFF -> ephemeral mode (no Forget menu item, pageCount stays null).
      await tester.enterText(
        find.byKey(const Key('pdf_password_field')),
        'correct',
      );
      await tester.tap(find.byKey(const Key('pdf_password_submit')));
      await _settleIo(tester);

      expect(find.text('Page 1 of 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('reader_more_menu')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('reader_menu_forget_password')),
        findsNothing,
      );
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // Navigate to page 2 and go back -> ephemeral does NOT persist page count or position.
      await tester.tap(find.byKey(const Key('reader_next_button')));
      await _settleIo(tester);
      await tester.tap(find.byKey(const Key('reader_back_button')));
      await _settleIo(tester);

      final refreshedAfterEphemeral = (await tester.runAsync(
        () => harness.library.getDocument(doc.id),
      ))!;
      expect(refreshedAfterEphemeral.pageCount, isNull);

      // Reopen with Remember password ON -> persistent mode -> Forget saved password wipes disk immediately!
      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);
      await tester.enterText(
        find.byKey(const Key('pdf_password_field')),
        'correct',
      );
      await tester.tap(find.byKey(const Key('remember_password_checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pdf_password_submit')));
      await _settleIo(tester);

      expect(harness.credentialStore.entries[doc.id], 'correct');
      await tester.tap(find.byKey(const Key('reader_more_menu')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('reader_menu_forget_password')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('reader_menu_forget_password')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forget password'));
      await _settleIo(tester);

      expect(harness.credentialStore.entries.containsKey(doc.id), isFalse);
      // Session remains readable in memory until closed.
      expect(find.text('Page 1 of 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('reader_back_button')));
      await _settleIo(tester);

      // Delete local PDF externally -> opening shows missing-document dialog -> Remove from library.
      await tester.runAsync(
        () => File(harness.library.pdfPathFor(doc.id)).delete(),
      );
      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);
      expect(find.text('Document file missing'), findsOneWidget);
      await tester.tap(find.text('Remove from library'));
      await _settleIo(tester);
      expect(harness.controller.allDocuments, isEmpty);
    },
  );

  testWidgets(
    'T-09: Lifecycle flush persists reading position immediately before debounce elapses',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: true),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      final docFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'Resume.pdf',
          'resume-5-pages',
          data: FakePdfDocumentData(
            pages: List<List<TextLine>>.generate(
              5,
              (i) => <TextLine>[
                TextLine(
                  text: 'Page ${i + 1} content.',
                  bounds: const Rect.fromLTRB(50, 50, 220, 68),
                ),
              ],
            ),
          ),
        ),
      ))!;

      final doc = (await tester.runAsync(
        () async =>
            (await harness.library.importFiles(<String>[docFile.path]))
                .items
                .single
                .document!,
      ))!;
      await tester.runAsync(harness.controller.refreshDocuments);

      await tester.pumpWidget(
        DalilLiteApp(
          controller: harness.controller,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);

      // Jump to page 5 via Go to page.
      await tester.tap(find.byKey(const Key('reader_page_indicator')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('go_to_page_field')), '5');
      await tester.tap(find.byKey(const Key('go_to_page_submit')));
      await _settleIo(tester);
      expect(find.text('Page 5 of 5'), findsOneWidget);

      // Trigger immediate lifecycle flush (same hook called on Android pause / Windows didRequestAppExit).
      await tester.runAsync(harness.controller.flushActiveSession);
      await tester.runAsync(() => harness.controller.activeSession!.close());

      // Reopen fresh session -> resumes on page 5 (index 4).
      final reopened = (await tester.runAsync(
        () => harness.library.openDocument(doc.id),
      ))!;
      expect(reopened.currentPageIndex, 4);
      await tester.runAsync(reopened.close);
    },
  );
}
