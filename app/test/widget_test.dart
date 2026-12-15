import 'package:dalil_lite/main.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Finder _harnessScrollable() => find
    .descendant(
      of: find.byKey(const Key('harness_scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

void main() {
  testWidgets(
    'Gate 1 harness renders all 4 widget candidates with EN/AR text',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        DalilLiteApp(openPdfPageCount: ({String? filePath}) async => 1),
      );

      expect(find.text('Dalil Lite'), findsOneWidget);
      expect(find.text('1A. Focusable Text widget'), findsOneWidget);
      expect(find.text('1B. SelectableText widget'), findsOneWidget);
      expect(find.text('1C. Read-only TextField widget'), findsOneWidget);
      expect(find.text('1D. Editable TextField widget'), findsOneWidget);
      expect(find.byType(SelectableText), findsNWidgets(2));
      expect(find.byKey(const Key('readonly_en_field')), findsOneWidget);
      expect(find.byKey(const Key('readonly_ar_field')), findsOneWidget);
      expect(find.byKey(const Key('editable_test_field')), findsOneWidget);
      expect(find.byKey(const Key('tagged_ar_field')), findsOneWidget);
      expect(find.byKey(const Key('tagged_en_field')), findsOneWidget);
      expect(find.byKey(const Key('tagged_mixed_field')), findsOneWidget);
      expect(find.byKey(const Key('tagged_mixed_rich_text')), findsOneWidget);
    },
  );

  testWidgets(
    '1E mixed read-only TextField emits ar and en LocaleStringAttributes',
    (WidgetTester tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          DalilLiteApp(openPdfPageCount: ({String? filePath}) async => 1),
        );

        final mixedEditable = find.descendant(
          of: find.byKey(const Key('tagged_mixed_field')),
          matching: find.byType(EditableText),
        );
        final node = tester.getSemantics(mixedEditable);
        final locales = node.attributedValue.attributes
            .whereType<LocaleStringAttribute>()
            .map((attr) => attr.locale.languageCode)
            .toSet();

        expect(locales, containsAll(<String>['ar', 'en']));
      } finally {
        semanticsHandle.dispose();
      }
    },
  );

  testWidgets('Gate 1 harness triggers liveRegion and sendAnnouncement', (
    WidgetTester tester,
  ) async {
    final announced = <String>[];
    await tester.pumpWidget(
      DalilLiteApp(
        openPdfPageCount: ({String? filePath}) async => 1,
        sendAnnouncement: (context, message, direction) async {
          announced.add(message);
        },
      ),
    );

    final liveBtn = find.text('Trigger liveRegion update');
    await tester.scrollUntilVisible(
      liveBtn,
      200,
      scrollable: _harnessScrollable(),
    );
    for (var i = 0; i < 6; i++) {
      await tester.tap(liveBtn);
      await tester.pumpAndSettle();
    }
    expect(find.text('Live region update 6: Page 1 of 5'), findsOneWidget);

    final announceBtn = find.text('Trigger sendAnnouncement');
    await tester.scrollUntilVisible(
      announceBtn,
      200,
      scrollable: _harnessScrollable(),
    );
    await tester.tap(announceBtn);
    await tester.pumpAndSettle();
    expect(announced, equals(['Explicit announcement 1: Page 1 of 5']));
    expect(find.text('Explicit announcement 1: Page 1 of 5'), findsOneWidget);
  });

  testWidgets('Gate 1 autofocused AlertDialog restores focus on close', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      DalilLiteApp(openPdfPageCount: ({String? filePath}) async => 1),
    );

    final openDialogBtn = find.text('Open autofocused dialog');
    await tester.scrollUntilVisible(
      openDialogBtn,
      250,
      scrollable: _harnessScrollable(),
    );
    await tester.tap(openDialogBtn);
    await tester.pumpAndSettle();

    expect(find.text('Go to page (Dialog test)'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '42',
    );
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(find.text('Go to page (Dialog test)'), findsNothing);
    expect(
      find.textContaining('Dialog confirmed: "42". Focus restored.'),
      findsOneWidget,
    );
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      equals('Open autofocused dialog'),
    );
  });

  testWidgets('DalilLiteApp opens built-in sample PDF and surfaces errors', (
    WidgetTester tester,
  ) async {
    String? receivedPath = 'sentinel';
    await tester.pumpWidget(
      DalilLiteApp(
        openPdfPageCount: ({String? filePath}) async {
          receivedPath = filePath;
          if (filePath != null && filePath.isNotEmpty) {
            throw const FormatException('corrupt PDF');
          }
          return 3;
        },
      ),
    );

    final sampleBtn = find.text('Open built-in sample PDF');
    await tester.scrollUntilVisible(
      sampleBtn,
      300,
      scrollable: _harnessScrollable(),
    );
    await tester.tap(sampleBtn);
    await tester.pumpAndSettle();
    expect(receivedPath, isNull);
    expect(find.text('Pages: 3'), findsOneWidget);

    final pathField = find.byKey(const Key('pdf_path_field'));
    await tester.scrollUntilVisible(
      pathField,
      200,
      scrollable: _harnessScrollable(),
    );
    await tester.enterText(pathField, r'C:\tmp\broken.pdf');
    final openPathBtn = find.text('Open PDF from path');
    await tester.scrollUntilVisible(
      openPathBtn,
      200,
      scrollable: _harnessScrollable(),
    );
    await tester.tap(openPathBtn);
    await tester.pumpAndSettle();

    expect(receivedPath, r'C:\tmp\broken.pdf');
    expect(find.textContaining('Failed to open PDF:'), findsOneWidget);
  });
}
