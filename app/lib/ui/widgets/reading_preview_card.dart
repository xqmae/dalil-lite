import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/app_themes.dart';

/// Live bilingual reading preview rendered directly at [fontSizePt] without OS
/// `textScaler` multiplication, matching Reader typography (`NotoSansArabic`,
/// `height: 1.65`) and per-paragraph BiDi isolation.
class ReadingPreviewCard extends StatelessWidget {
  const ReadingPreviewCard({super.key, required this.fontSizePt});

  final double fontSizePt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final readerStyle = TextStyle(
      fontFamily: AppThemes.fontFamily,
      fontSize: fontSizePt,
      height: AppThemes.readerLineHeight,
      color: theme.colorScheme.onSurface,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.onboardingPreviewLabel,
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 12),
            MediaQuery.withNoTextScaling(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      l10n.onboardingPreviewArabic,
                      key: const Key('preview_arabic_text'),
                      style: readerStyle,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      l10n.onboardingPreviewEnglish,
                      key: const Key('preview_english_text'),
                      style: readerStyle,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
