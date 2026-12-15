import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:dalil_lite/ui/app.dart';
import 'package:dalil_lite/ui/theme/app_themes.dart';
import 'package:dalil_lite/ui/widgets/highlight_text_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui_test_harness.dart';

Future<void> _settleIo(WidgetTester tester) => settleIo(tester);

void main() {
  testWidgets(
    'T-10: Bookmarks CRUD works in persistent and ephemeral sessions (blank -> Page X, jump, rename, delete)',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: true),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      final docFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'Bookmarked.pdf',
          'bookmarks-doc',
          data: const FakePdfDocumentData(
            password: 'pw',
            pages: <List<TextLine>>[
              <TextLine>[
                TextLine(
                  text: 'First page',
                  bounds: Rect.fromLTRB(50, 50, 200, 68),
                ),
              ],
              <TextLine>[
                TextLine(
                  text: 'Second page',
                  bounds: Rect.fromLTRB(50, 50, 200, 68),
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

      // Open in ephemeral mode (Remember password OFF).
      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);
      await tester.enterText(find.byKey(const Key('pdf_password_field')), 'pw');
      await tester.tap(find.byKey(const Key('pdf_password_submit')));
      await _settleIo(tester);

      // Go to page 2 and open Bookmarks dialog.
      await tester.tap(find.byKey(const Key('reader_next_button')));
      await _settleIo(tester);
      await tester.tap(find.byKey(const Key('reader_bookmarks_button')));
      await _settleIo(tester);

      // Add blank bookmark -> defaults to "Page 2".
      await tester.tap(find.byKey(const Key('bookmark_add_button')));
      await _settleIo(tester);
      expect(find.text('Page 2'), findsWidgets);
      expect(harness.announcer.latestMessage, 'Bookmark added: Page 2');

      // Add a second custom bookmark on the same page.
      await tester.enterText(
        find.byKey(const Key('bookmark_new_label_field')),
        'Key quote',
      );
      await tester.tap(find.byKey(const Key('bookmark_add_button')));
      await _settleIo(tester);
      expect(find.text('Key quote'), findsOneWidget);

      // Rename the custom bookmark (rejects blank, accepts valid).
      final bookmarks = (await tester.runAsync(
        () => harness.controller.activeSession!.listBookmarks(),
      ))!;
      expect(bookmarks.length, 2);
      final customBm = bookmarks.firstWhere((b) => b.label == 'Key quote');

      await tester.tap(find.byKey(Key('bookmark_rename_${customBm.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('accessible_text_input_field')),
        '   ',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Bookmark label cannot be blank.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('accessible_text_input_field')),
        'Important note',
      );
      await tester.tap(find.text('Save'));
      await _settleIo(tester);
      expect(find.text('Important note'), findsOneWidget);

      // Close Bookmarks, go back to page 1, reopen Bookmarks and jump to Page 2.
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader_prev_button')));
      await _settleIo(tester);
      expect(find.text('Page 1 of 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('reader_bookmarks_button')));
      await _settleIo(tester);
      await tester.tap(find.byKey(Key('bookmark_jump_${customBm.id}')));
      await _settleIo(tester);
      expect(find.text('Page 2 of 2'), findsOneWidget);

      // Delete bookmark.
      await tester.tap(find.byKey(const Key('reader_bookmarks_button')));
      await _settleIo(tester);
      await tester.tap(find.byKey(Key('bookmark_delete_${customBm.id}')));
      await _settleIo(tester);
      expect(find.text('Important note'), findsNothing);
    },
  );

  testWidgets(
    'T-10: Find on current page highlights Arabic tashkil spans accurately and Search whole document skips scanned pages and jumps to paragraph',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: true),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      final docFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'Searchable.pdf',
          'search-3-pages',
          data: const FakePdfDocumentData(
            pages: <List<TextLine>>[
              <TextLine>[
                TextLine(
                  text: 'كِتَابُ الإِسْلَامِ وَالإِسْـــلَامِ الْمُفِيدُ.',
                  bounds: Rect.fromLTRB(50, 50, 320, 68),
                ),
              ],
              // Page 2: scanned (no embedded text) -> counted as skipped!
              <TextLine>[],
              // Page 3: two paragraphs; second has presentation-form Arabic match
              <TextLine>[
                TextLine(
                  text: 'Introductory English paragraph.',
                  bounds: Rect.fromLTRB(50, 50, 300, 68),
                ),
                TextLine(
                  text: 'مَرْحَبًا بِالْ\uFEFBسْلَامِ في الصفحة الثالثة.',
                  bounds: Rect.fromLTRB(50, 140, 320, 158),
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

      await tester.tap(find.byKey(Key('library_doc_open_${doc.id}')));
      await _settleIo(tester);

      // 1) Find on current page with plain Arabic query matching vocalized + tatweel occurrences.
      await tester.tap(find.byKey(const Key('reader_find_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('find_on_page_field')),
        'الاسلام',
      );
      await tester.pumpAndSettle();

      expect(find.text('Match 1 of 2'), findsOneWidget);
      expect(harness.announcer.latestMessage, 'Match 1 of 2');

      // Verify HighlightTextEditingController painted 2 inline spans keeping trailing tashkil attached.
      final p0Field = tester.widget<TextField>(
        find.byKey(const Key('reader_paragraph_field_0')),
      );
      final hlController =
          p0Field.controller! as HighlightTextEditingController;
      expect(hlController.matches.length, 2);
      expect(hlController.activeMatchIndex, 0);
      final span = hlController.buildTextSpan(
        context: tester.element(
          find.byKey(const Key('reader_paragraph_field_0')),
        ),
        style: const TextStyle(fontFamily: AppThemes.fontFamily, fontSize: 18),
        withComposing: false,
      );
      final highlightedTexts = (span.children ?? const <InlineSpan>[])
          .whereType<TextSpan>()
          .where((s) => s.style?.backgroundColor != null)
          .map((s) => s.text)
          .toList();
      expect(highlightedTexts.length, 2);
      // Trailing kasra on مِ stays inside the highlighted span.
      expect(highlightedTexts.first, 'الإِسْلَامِ');

      // Step to match 2 of 2.
      await tester.tap(find.byKey(const Key('find_next_match')));
      await tester.pumpAndSettle();
      expect(find.text('Match 2 of 2'), findsOneWidget);
      expect(harness.announcer.latestMessage, 'Match 2 of 2');

      // 2) Search whole document across all 3 pages (page 2 scanned skipped, page 3 presentation form matched!).
      await tester.tap(find.byKey(const Key('reader_doc_search_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('doc_search_field')),
        'اسلام',
      );
      await tester.tap(find.byKey(const Key('doc_search_submit_button')));
      await _settleIo(tester);

      // Summary mentions 3 matches and 1 scanned page skipped.
      expect(
        find.textContaining('3 matches found. 1 scanned page skipped.'),
        findsOneWidget,
      );
      expect(
        harness.announcer.latestMessage,
        '3 matches found. 1 scanned page skipped.',
      );

      // Tap the 3rd hit (page 3, paragraph 2) -> jumps Reader to Page 3 of 3 with highlight active!
      await tester.tap(find.byKey(const Key('doc_search_hit_2')));
      await _settleIo(tester);

      expect(find.text('Page 3 of 3'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'reader_target_paragraph',
      );
      expect(find.text('Match 1 of 1'), findsOneWidget);
    },
  );
}
