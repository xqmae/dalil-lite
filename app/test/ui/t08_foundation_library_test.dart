import 'package:dalil_lite/library/library_models.dart';
import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/text/document_text.dart';
import 'package:dalil_lite/ui/app.dart';
import 'package:dalil_lite/ui/theme/app_themes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui_test_harness.dart';

Future<void> _settleIo(WidgetTester tester) => settleIo(tester);

void main() {
  testWidgets(
    'T-08: 3-step onboarding supports Back/Next/Skip, persists preferences, and stays dismissed on restart',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: false),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      await tester.pumpWidget(
        DalilLiteApp(
          controller: harness.controller,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Language -> pick Arabic (mirrors UI to RTL).
      expect(find.text('Step 1 of 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_lang_ar')));
      await _settleIo(tester);

      // UI is now Arabic RTL, while English preview remains LTR and Arabic remains RTL.
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('onboarding_next_button'))),
        ),
        TextDirection.rtl,
      );
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('preview_english_text'))),
        ),
        TextDirection.ltr,
      );
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('preview_arabic_text'))),
        ),
        TextDirection.rtl,
      );

      // Switch back to English for clear assertions and advance Step 1 -> Step 2 -> Back -> Step 2 -> Step 3.
      await tester.tap(find.byKey(const Key('onboarding_lang_en')));
      await _settleIo(tester);

      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Step 2 of 3'), findsOneWidget);

      await tester.tap(find.byKey(const Key('onboarding_theme_dark')));
      await _settleIo(tester);
      await tester.tap(
        find.byKey(const Key('onboarding_high_contrast_switch')),
      );
      await _settleIo(tester);

      // Back works.
      await tester.tap(find.byKey(const Key('onboarding_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 3'), findsOneWidget);

      // Forward to Step 3 and finish.
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Step 3 of 3'), findsOneWidget);

      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await _settleIo(tester);

      // Landed on Library screen with empty state (search hidden when empty).
      expect(find.byKey(const Key('library_empty_title')), findsOneWidget);
      expect(find.byKey(const Key('library_search_field')), findsNothing);

      // Simulate restart -> persisted settings restored, onboarding does not reappear.
      final restartedController = (await tester.runAsync(harness.restart))!;
      expect(restartedController.settings.hasCompletedOnboarding, isTrue);
      expect(restartedController.settings.localeCode, 'en');
      expect(restartedController.settings.themeMode, AppThemeMode.dark);
      expect(restartedController.settings.highContrast, isTrue);

      await tester.pumpWidget(
        DalilLiteApp(
          controller: restartedController,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library_empty_title')), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsNothing);
    },
  );

  testWidgets(
    'T-08: Skip finishes onboarding, 4 themes switch cleanly, and chrome scaling clamps while Reader font stays unscaled',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(onboardingCompleted: false),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      // Simulate extreme OS text scale factor 3.0x.
      tester.platformDispatcher.textScaleFactorTestValue = 3.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        DalilLiteApp(
          controller: harness.controller,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      // Skip directly to Library.
      await tester.tap(find.byKey(const Key('onboarding_skip_button')));
      await _settleIo(tester);
      expect(find.byKey(const Key('library_empty_title')), findsOneWidget);

      // Open Settings and verify clamped chrome textScaler <= 1.75x.
      await tester.tap(find.byKey(const Key('library_settings_button')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_font_size_label')),
        200,
      );
      final chromeScaler = MediaQuery.textScalerOf(
        tester.element(find.byKey(const Key('settings_font_size_label'))),
      );
      expect(
        chromeScaler.scale(16),
        lessThanOrEqualTo(16 * AppThemes.maxChromeTextScale),
      );

      // Verify live Reader preview renders with unscaled MediaQuery (1.0x).
      await tester.scrollUntilVisible(
        find.byKey(const Key('preview_arabic_text')),
        200,
      );
      final previewScaler = MediaQuery.textScalerOf(
        tester.element(find.byKey(const Key('preview_arabic_text'))),
      );
      expect(previewScaler.scale(24), equals(24));

      // Toggle all 4 theme combinations without error.
      const visibleKey = Key('preview_arabic_text');
      await tester.runAsync(() async {
        await harness.controller.setThemeMode(AppThemeMode.light);
        await harness.controller.setHighContrast(false);
      });
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byKey(visibleKey))).brightness,
        Brightness.light,
      );

      await tester.runAsync(() async {
        await harness.controller.setHighContrast(true);
      });
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byKey(visibleKey))).colorScheme.onSurface,
        const Color(0xFF000000),
      );

      await tester.runAsync(() async {
        await harness.controller.setThemeMode(AppThemeMode.dark);
        await harness.controller.setHighContrast(false);
      });
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byKey(visibleKey))).brightness,
        Brightness.dark,
      );

      await tester.runAsync(() async {
        await harness.controller.setHighContrast(true);
      });
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byKey(visibleKey))).colorScheme.surface,
        const Color(0xFF000000),
      );
    },
  );

  testWidgets(
    'T-08: Library single/batch import summary, duplicate announcement, Arabic filter, rename validation, delete, and Android temp cleanup',
    (WidgetTester tester) async {
      final harness = (await tester.runAsync(
        () => UiTestHarness.create(
          onboardingCompleted: true,
          platform: TargetPlatform.android,
        ),
      ))!;
      addTearDown(() => tester.runAsync(harness.dispose));

      // Startup Android clearTemporaryFiles called once during initialize().
      expect(harness.picker.clearTemporaryFilesCalls, 1);

      final arabicFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'الإِسْلَامُ.pdf',
          'arabic-doc',
          data: const FakePdfDocumentData(
            pages: <List<TextLine>>[
              <TextLine>[
                TextLine(
                  text: 'بِسْمِ اللَّهِ',
                  bounds: Rect.fromLTRB(50, 50, 200, 68),
                ),
              ],
            ],
          ),
        ),
      ))!;
      final englishFile = (await tester.runAsync(
        () => harness.writeSourcePdf(
          'Handbook.pdf',
          'english-doc',
          data: const FakePdfDocumentData(
            pages: <List<TextLine>>[
              <TextLine>[
                TextLine(
                  text: 'Chapter one.',
                  bounds: Rect.fromLTRB(50, 50, 200, 68),
                ),
              ],
            ],
          ),
        ),
      ))!;
      final corruptFile = (await tester.runAsync(
        () => harness.writeSourcePdf('broken.pdf', 'corrupt-doc'),
      ))!;

      await tester.pumpWidget(
        DalilLiteApp(
          controller: harness.controller,
          announcer: harness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      // Single import first.
      harness.picker.nextPaths = <String>[arabicFile.path];
      await tester.tap(find.byKey(const Key('library_import_button')));
      await _settleIo(tester);

      expect(harness.controller.allDocuments.length, 1);
      expect(harness.announcer.latestMessage, contains('Imported'));
      // clearTemporaryFiles called again in finally on Android.
      expect(harness.picker.clearTemporaryFilesCalls, 2);

      // Re-importing single duplicate announces "Already in library: <title>".
      harness.picker.nextPaths = <String>[arabicFile.path];
      await tester.tap(find.byKey(const Key('library_import_button')));
      await _settleIo(tester);
      expect(
        harness.announcer.latestMessage,
        'Already in library: الإِسْلَامُ',
      );

      // Batch import: 1 new + 1 duplicate + 1 corrupt -> single summary announcement.
      harness.picker.nextPaths = <String>[
        englishFile.path,
        arabicFile.path,
        corruptFile.path,
      ];
      await tester.tap(find.byKey(const Key('library_import_button')));
      await _settleIo(tester);

      expect(harness.controller.allDocuments.length, 2);
      expect(
        harness.announcer.latestMessage,
        contains('1 imported, 1 already in library, 1 failed'),
      );
      expect(
        harness.announcer.latestMessage,
        contains('Already in library: الإِسْلَامُ'),
      );

      // Search library matches Arabic without tashkil/hamza.
      await tester.enterText(
        find.byKey(const Key('library_search_field')),
        'الاسلام',
      );
      await _settleIo(tester);
      expect(harness.controller.visibleDocuments.length, 1);
      expect(
        harness.controller.visibleDocuments.single.displayName,
        'الإِسْلَامُ',
      );

      await tester.tap(find.byKey(const Key('library_search_clear')));
      await _settleIo(tester);
      expect(harness.controller.visibleDocuments.length, 2);

      // Rename: reject blank, accept valid.
      final handbookDoc = harness.controller.allDocuments.firstWhere(
        (d) => d.displayName == 'Handbook',
      );
      await tester.tap(find.byKey(Key('library_doc_rename_${handbookDoc.id}')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('accessible_text_input_field')),
        '   ',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Title cannot be blank.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('accessible_text_input_field')),
        'User Guide',
      );
      await tester.tap(find.text('Save'));
      await _settleIo(tester);
      expect(find.text('User Guide'), findsOneWidget);
      expect(harness.announcer.latestMessage, 'Renamed to User Guide');

      // Delete with confirmation removes document from library and disk.
      await tester.tap(find.byKey(Key('library_doc_delete_${handbookDoc.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await _settleIo(tester);
      expect(find.text('User Guide'), findsNothing);
      expect(harness.controller.allDocuments.length, 1);
      expect(harness.announcer.latestMessage, 'Deleted User Guide');
    },
  );
}
