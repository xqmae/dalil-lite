import 'package:material_ui/material_ui.dart';

import '../../library/library_models.dart';
import '../l10n/generated/app_localizations.dart';
import '../state/app_controller.dart';
import '../widgets/reading_preview_card.dart';

/// Accessible Settings screen persisting preferences immediately to SQLite
/// (`app_settings`). Can be opened from both Library and Reader (returning to
/// the exact active page with updated theme/font/locale applied live).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final settings = controller.settings;
        final points = settings.fontSizePt.round();

        return Scaffold(
          appBar: AppBar(title: Text(l10n.settingsTitle)),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: <Widget>[
                _SectionHeader(title: l10n.settingsLanguageSection),
                RadioGroup<String?>(
                  groupValue: settings.localeCode,
                  onChanged: (value) => controller.setLocaleCode(value),
                  child: Column(
                    children: <Widget>[
                      RadioListTile<String?>(
                        key: const Key('settings_lang_system'),
                        value: null,
                        title: Text(l10n.settingsLanguageSystem),
                      ),
                      RadioListTile<String?>(
                        key: const Key('settings_lang_en'),
                        value: 'en',
                        title: Text(l10n.settingsLanguageEnglish),
                      ),
                      RadioListTile<String?>(
                        key: const Key('settings_lang_ar'),
                        value: 'ar',
                        title: Text(l10n.settingsLanguageArabic),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 32),
                _SectionHeader(title: l10n.settingsThemeSection),
                RadioGroup<AppThemeMode>(
                  groupValue: settings.themeMode,
                  onChanged: (value) {
                    if (value != null) {
                      controller.setThemeMode(value);
                    }
                  },
                  child: Column(
                    children: <Widget>[
                      RadioListTile<AppThemeMode>(
                        key: const Key('settings_theme_system'),
                        value: AppThemeMode.system,
                        title: Text(l10n.settingsThemeSystem),
                      ),
                      RadioListTile<AppThemeMode>(
                        key: const Key('settings_theme_light'),
                        value: AppThemeMode.light,
                        title: Text(l10n.settingsThemeLight),
                      ),
                      RadioListTile<AppThemeMode>(
                        key: const Key('settings_theme_dark'),
                        value: AppThemeMode.dark,
                        title: Text(l10n.settingsThemeDark),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  key: const Key('settings_high_contrast_switch'),
                  value: settings.highContrast,
                  title: Text(l10n.settingsHighContrast),
                  subtitle: Text(l10n.settingsHighContrastDescription),
                  onChanged: (value) => controller.setHighContrast(value),
                ),
                const Divider(height: 32),
                _SectionHeader(title: l10n.settingsFontSizeSection),
                const SizedBox(height: 8),
                Text(
                  l10n.settingsFontSizeValue(points),
                  key: const Key('settings_font_size_label'),
                  style: theme.textTheme.titleMedium,
                ),
                Slider(
                  key: const Key('settings_font_slider'),
                  min: AppSettings.minFontSizePt,
                  max: AppSettings.maxFontSizePt,
                  divisions:
                      (AppSettings.maxFontSizePt - AppSettings.minFontSizePt)
                          .round(),
                  value: settings.fontSizePt,
                  label: l10n.settingsFontSizeValue(points),
                  semanticFormatterCallback: (value) =>
                      l10n.settingsFontSizeValue(value.round()),
                  onChanged: (value) => controller.setFontSizePt(value),
                ),
                const SizedBox(height: 12),
                ReadingPreviewCard(fontSizePt: settings.fontSizePt),
                const Divider(height: 32),
                _SectionHeader(title: l10n.settingsOcrSection),
                SwitchListTile(
                  key: const Key('settings_auto_ocr_switch'),
                  value: settings.autoOcrEmptyPages,
                  title: Text(l10n.settingsAutoOcrEmptyPages),
                  subtitle: Text(l10n.settingsAutoOcrDescription),
                  onChanged: (value) => controller.setAutoOcrEmptyPages(value),
                ),
                const Divider(height: 32),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      l10n.settingsVoiceSelectionNote,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
    );
  }
}
