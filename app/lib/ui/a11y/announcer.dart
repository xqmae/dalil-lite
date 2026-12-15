import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// Platform-split accessibility announcement controller per ADR 0002:
///
/// - On **Windows** (NVDA): sends announcements via
///   [SemanticsService.sendAnnouncement] and never mounts a `liveRegion: true`
///   node.
/// - On **Android** (TalkBack) and other platforms: updates a single
///   `Semantics(liveRegion: true)` node and never calls `sendAnnouncement`.
///
/// Never fires both channels on the same platform so neither NVDA nor TalkBack
/// double-announces.
class AppAnnouncer extends ChangeNotifier {
  AppAnnouncer({this._platformOverride});

  final TargetPlatform? _platformOverride;
  String _latestMessage = '';
  int _revision = 0;
  final List<String> _history = <String>[];

  String get latestMessage => _latestMessage;
  int get revision => _revision;

  /// Recorded announcements in chronological order (useful for widget tests).
  List<String> get history => List<String>.unmodifiable(_history);

  bool get usesDirectServiceAnnouncement {
    final platform = _platformOverride ?? defaultTargetPlatform;
    return platform == TargetPlatform.windows;
  }

  void announce(BuildContext context, String message) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    _latestMessage = trimmed;
    _revision++;
    _history.add(trimmed);

    if (usesDirectServiceAnnouncement) {
      final view = View.maybeOf(context);
      final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
      if (view != null) {
        SemanticsService.sendAnnouncement(view, trimmed, direction);
      }
    } else {
      notifyListeners();
    }
  }

  /// Convenience lookup from any descendant widget.
  static void announceFrom(BuildContext context, String message) {
    final announcer = AppAnnouncerScope.maybeOf(context);
    if (announcer != null) {
      announcer.announce(context, message);
    }
  }
}

/// Provides an [AppAnnouncer] to the widget subtree and hosts the single
/// Android/non-Windows `Semantics(liveRegion: true)` node.
class AppAnnouncerScope extends StatefulWidget {
  const AppAnnouncerScope({
    super.key,
    required this.announcer,
    required this.child,
  });

  final AppAnnouncer announcer;
  final Widget child;

  static AppAnnouncer? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_AppAnnouncerInherited>()
        ?.announcer;
  }

  static AppAnnouncer of(BuildContext context) {
    final announcer = maybeOf(context);
    assert(announcer != null, 'No AppAnnouncerScope found in widget tree.');
    return announcer!;
  }

  @override
  State<AppAnnouncerScope> createState() => _AppAnnouncerScopeState();
}

class _AppAnnouncerScopeState extends State<AppAnnouncerScope> {
  @override
  void initState() {
    super.initState();
    widget.announcer.addListener(_onAnnounced);
  }

  @override
  void didUpdateWidget(covariant AppAnnouncerScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.announcer != widget.announcer) {
      oldWidget.announcer.removeListener(_onAnnounced);
      widget.announcer.addListener(_onAnnounced);
    }
  }

  @override
  void dispose() {
    widget.announcer.removeListener(_onAnnounced);
    super.dispose();
  }

  void _onAnnounced() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final announcer = widget.announcer;
    final showLiveRegion =
        !announcer.usesDirectServiceAnnouncement &&
        announcer.latestMessage.isNotEmpty;

    return _AppAnnouncerInherited(
      announcer: announcer,
      child: Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          widget.child,
          if (showLiveRegion)
            Positioned(
              left: 0,
              top: 0,
              width: 1,
              height: 1,
              child: IgnorePointer(
                child: Semantics(
                  key: const Key('app_live_region'),
                  liveRegion: true,
                  container: true,
                  label: announcer.latestMessage,
                  child: const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppAnnouncerInherited extends InheritedWidget {
  const _AppAnnouncerInherited({required this.announcer, required super.child});

  final AppAnnouncer announcer;

  @override
  bool updateShouldNotify(covariant _AppAnnouncerInherited oldWidget) {
    return oldWidget.announcer != announcer;
  }
}
