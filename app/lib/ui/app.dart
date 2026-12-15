import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';

import 'a11y/announcer.dart';
import 'l10n/generated/app_localizations.dart';
import 'screens/library_screen.dart';
import 'screens/welcome_screen.dart';
import 'state/app_controller.dart';
import 'theme/app_themes.dart';

/// Root Dalil Lite application widget (`T-08`–`T-10`).
///
/// Wires:
/// - EN/AR localization (`AppLocalizations` + decoupled `GlobalMaterialLocalizations`)
/// - 4 accessible themes (`Light`, `Dark`, `High-Contrast Light`, `High-Contrast Dark`)
/// - Clamped UI chrome text scaling (`<= 1.75x`, while Reader text renders
///   directly at `fontSizePt` via `MediaQuery.withNoTextScaling`)
/// - Platform-split [AppAnnouncerScope] (ADR 0002)
/// - `WidgetsBindingObserver` flushing active `DocumentSession` reading
///   position immediately on Android backgrounding and Windows window close.
class DalilLiteApp extends StatefulWidget {
  const DalilLiteApp({super.key, required this.controller, this.announcer});

  final AppController controller;
  final AppAnnouncer? announcer;

  @override
  State<DalilLiteApp> createState() => _DalilLiteAppState();
}

class _DalilLiteAppState extends State<DalilLiteApp>
    with WidgetsBindingObserver {
  late AppAnnouncer _announcer;
  late bool _ownsAnnouncer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAnnouncer();
  }

  void _initAnnouncer() {
    _ownsAnnouncer = widget.announcer == null;
    _announcer =
        widget.announcer ??
        AppAnnouncer(platformOverride: widget.controller.platform);
  }

  @override
  void didUpdateWidget(covariant DalilLiteApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.announcer != widget.announcer) {
      if (_ownsAnnouncer) {
        _announcer.dispose();
      }
      _initAnnouncer();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsAnnouncer) {
      _announcer.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(widget.controller.flushActiveSession());
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await widget.controller.flushActiveSession();
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final settings = widget.controller.settings;

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (context) =>
              AppLocalizations.of(context)?.appTitle ?? 'Dalil Lite',
          locale: widget.controller.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          themeMode: AppThemes.toFlutterThemeMode(settings.themeMode),
          theme: AppThemes.light(highContrast: settings.highContrast),
          darkTheme: AppThemes.dark(highContrast: settings.highContrast),
          builder: (context, child) {
            final mediaQuery = MediaQuery.of(context);
            final clampedScaler = mediaQuery.textScaler.clamp(
              minScaleFactor: 1.0,
              maxScaleFactor: AppThemes.maxChromeTextScale,
            );
            return MediaQuery(
              data: mediaQuery.copyWith(textScaler: clampedScaler),
              child: AppAnnouncerScope(
                announcer: _announcer,
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: settings.hasCompletedOnboarding
              ? LibraryScreen(controller: widget.controller)
              : WelcomeScreen(controller: widget.controller),
        );
      },
    );
  }
}
