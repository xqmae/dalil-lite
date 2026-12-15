import 'package:dalil_lite/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('DalilLiteApp renders app title and opens built-in sample PDF', (
    WidgetTester tester,
  ) async {
    String? receivedPath = 'sentinel';
    await tester.pumpWidget(
      DalilLiteApp(
        openPdfPageCount: ({String? filePath}) async {
          receivedPath = filePath;
          return 3;
        },
      ),
    );

    expect(find.text('Dalil Lite'), findsOneWidget);

    await tester.tap(find.text('Open built-in sample PDF'));
    await tester.pumpAndSettle();

    expect(receivedPath, isNull);
    expect(find.text('Pages: 3'), findsOneWidget);
  });

  testWidgets('DalilLiteApp passes local file path and surfaces open errors', (
    WidgetTester tester,
  ) async {
    String? receivedPath;
    await tester.pumpWidget(
      DalilLiteApp(
        openPdfPageCount: ({String? filePath}) async {
          receivedPath = filePath;
          throw const FormatException('corrupt PDF');
        },
      ),
    );

    await tester.enterText(find.byType(TextField), r'C:\tmp\broken.pdf');
    await tester.tap(find.text('Open PDF from path'));
    await tester.pumpAndSettle();

    expect(receivedPath, r'C:\tmp\broken.pdf');
    expect(find.textContaining('Failed to open PDF:'), findsOneWidget);
  });
}
