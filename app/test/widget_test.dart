import 'package:dalil_lite/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('DalilLiteApp renders app title', (WidgetTester tester) async {
    await tester.pumpWidget(const DalilLiteApp());

    expect(find.text('Dalil Lite'), findsOneWidget);
  });
}
