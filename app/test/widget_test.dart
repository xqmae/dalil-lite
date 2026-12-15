import 'package:dalil_lite/ui/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/ui_test_harness.dart';

void main() {
  testWidgets(
    'DalilLiteApp boots into Welcome on fresh install and splits announcements per platform (ADR 0002)',
    (WidgetTester tester) async {
      // Windows: uses SemanticsService.sendAnnouncement and NEVER mounts liveRegion.
      final winHarness = (await tester.runAsync(
        () => UiTestHarness.create(
          onboardingCompleted: false,
          platform: TargetPlatform.windows,
        ),
      ))!;
      addTearDown(() => tester.runAsync(winHarness.dispose));

      await tester.pumpWidget(
        DalilLiteApp(
          controller: winHarness.controller,
          announcer: winHarness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Dalil Lite'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(winHarness.announcer.history, isNotEmpty);
      expect(find.byKey(const Key('app_live_region')), findsNothing);

      // Android: mounts single Semantics(liveRegion: true) node.
      final androidHarness = (await tester.runAsync(
        () => UiTestHarness.create(
          onboardingCompleted: false,
          platform: TargetPlatform.android,
        ),
      ))!;
      addTearDown(() => tester.runAsync(androidHarness.dispose));

      await tester.pumpWidget(
        DalilLiteApp(
          controller: androidHarness.controller,
          announcer: androidHarness.announcer,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(androidHarness.announcer.history, isNotEmpty);
      expect(find.byKey(const Key('app_live_region')), findsOneWidget);
    },
  );
}
