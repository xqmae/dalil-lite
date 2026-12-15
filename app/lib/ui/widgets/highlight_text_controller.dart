import 'package:material_ui/material_ui.dart';

import '../../text/document_text.dart';
import '../theme/app_themes.dart';

/// Read-only `TextEditingController` subclass that renders inline high-contrast
/// search highlights directly inside Gate 1's read-only multiline `TextField`,
/// preserving exact UTF-16 ranges (including trailing Arabic *tashkil* marks).
class HighlightTextEditingController extends TextEditingController {
  HighlightTextEditingController({
    super.text,
    this._matches = const <TextMatchRange>[],
    this._activeMatchIndex,
    this._highlightColors,
  });

  List<TextMatchRange> _matches;
  int? _activeMatchIndex;
  ReaderHighlightColors? _highlightColors;

  List<TextMatchRange> get matches => _matches;
  int? get activeMatchIndex => _activeMatchIndex;

  void updateHighlights({
    required List<TextMatchRange> matches,
    required int? activeMatchIndex,
    required ReaderHighlightColors? highlightColors,
  }) {
    _matches = matches;
    _activeMatchIndex = activeMatchIndex;
    _highlightColors = highlightColors;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final fullText = text;
    if (_matches.isEmpty || fullText.isEmpty) {
      return TextSpan(text: fullText, style: style);
    }

    final colors =
        _highlightColors ??
        Theme.of(context).extension<ReaderHighlightColors>();
    final children = <InlineSpan>[];
    var cursor = 0;

    for (var i = 0; i < _matches.length; i++) {
      final match = _matches[i];
      final start = match.start.clamp(0, fullText.length);
      final end = match.end.clamp(start, fullText.length);
      if (start < cursor || start == end) continue;

      if (start > cursor) {
        children.add(TextSpan(text: fullText.substring(cursor, start)));
      }

      final isActive = _activeMatchIndex == i;
      final bg = isActive
          ? (colors?.activeMatchBackground ?? const Color(0xFF1D4ED8))
          : (colors?.matchBackground ?? const Color(0xFFFEF08A));
      final fg = isActive
          ? (colors?.activeMatchForeground ?? const Color(0xFFFFFFFF))
          : (colors?.matchForeground ?? const Color(0xFF111827));

      children.add(
        TextSpan(
          text: fullText.substring(start, end),
          style: (style ?? const TextStyle()).copyWith(
            backgroundColor: bg,
            color: fg,
            fontWeight: isActive ? FontWeight.bold : null,
          ),
        ),
      );
      cursor = end;
    }

    if (cursor < fullText.length) {
      children.add(TextSpan(text: fullText.substring(cursor)));
    }

    return TextSpan(style: style, children: children);
  }
}
