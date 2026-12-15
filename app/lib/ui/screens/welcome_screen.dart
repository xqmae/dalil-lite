import 'package:material_ui/material_ui.dart';

import '../../library/library_models.dart';
import '../a11y/announcer.dart';
import '../l10n/generated/app_localizations.dart';
import '../state/app_controller.dart';
import '../widgets/reading_preview_card.dart';

/// Focused 3-step first-run onboarding wizard (`SPEC.md §6`, `AC-16`):
/// Step 1: Language -> Step 2: Theme & High-Contrast -> Step 3: Reader Font Size.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  int _stepIndex = 0;

  static const int _totalSteps = 3;

  Future<void> _finish() async {
    await widget.controller.completeOnboarding();
  }

  void _goToStep(int nextIndex) {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _stepIndex = nextIndex);
    final stepTitle = switch (nextIndex) {
      0 => l10n.onboardingLanguageTitle,
      1 => l10n.onboardingThemeTitle,
      _ => l10n.onboardingFontTitle,
    };
    AppAnnouncer.announceFrom(
      context,
      '${l10n.onboardingStepProgress(nextIndex + 1, _totalSteps)}: $stepTitle',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settings = widget.controller.settings;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.onboardingWelcomeTitle),
        actions: <Widget>[
          TextButton(
            key: const Key('onboarding_skip_button'),
            onPressed: _finish,
            child: Text(l10n.commonSkip),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.onboardingStepProgress(_stepIndex + 1, _totalSteps),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.onboardingWelcomeSubtitle,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  if (_stepIndex == 0)
                    _buildLanguageStep(l10n, theme, settings),
                  if (_stepIndex == 1) _buildThemeStep(l10n, theme, settings),
                  if (_stepIndex == 2) _buildFontStep(l10n, theme, settings),
                  const SizedBox(height: 20),
                  ReadingPreviewCard(fontSizePt: settings.fontSizePt),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: <Widget>[
                  if (_stepIndex > 0)
                    OutlinedButton(
                      key: const Key('onboarding_back_button'),
                      onPressed: () => _goToStep(_stepIndex - 1),
                      child: Text(l10n.commonBack),
                    ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('onboarding_next_button'),
                    onPressed: () {
                      if (_stepIndex < _totalSteps - 1) {
                        _goToStep(_stepIndex + 1);
                      } else {
                        _finish();
                      }
                    },
                    child: Text(
                      _stepIndex < _totalSteps - 1
                          ? l10n.commonNext
                          : l10n.commonFinish,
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

  Widget _buildLanguageStep(
    AppLocalizations l10n,
    ThemeData theme,
    AppSettings settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.onboardingLanguageTitle,
            style: theme.textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.onboardingLanguageSubtitle,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        RadioGroup<String?>(
          groupValue: settings.localeCode,
          onChanged: (value) => widget.controller.setLocaleCode(value),
          child: Column(
            children: <Widget>[
              RadioListTile<String?>(
                key: const Key('onboarding_lang_system'),
                value: null,
                title: Text(l10n.settingsLanguageSystem),
              ),
              RadioListTile<String?>(
                key: const Key('onboarding_lang_en'),
                value: 'en',
                title: Text(l10n.settingsLanguageEnglish),
              ),
              RadioListTile<String?>(
                key: const Key('onboarding_lang_ar'),
                value: 'ar',
                title: Text(l10n.settingsLanguageArabic),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildThemeStep(
    AppLocalizations l10n,
    ThemeData theme,
    AppSettings settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.onboardingThemeTitle,
            style: theme.textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Text(l10n.onboardingThemeSubtitle, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        RadioGroup<AppThemeMode>(
          groupValue: settings.themeMode,
          onChanged: (value) {
            if (value != null) {
              widget.controller.setThemeMode(value);
            }
          },
          child: Column(
            children: <Widget>[
              RadioListTile<AppThemeMode>(
                key: const Key('onboarding_theme_system'),
                value: AppThemeMode.system,
                title: Text(l10n.settingsThemeSystem),
              ),
              RadioListTile<AppThemeMode>(
                key: const Key('onboarding_theme_light'),
                value: AppThemeMode.light,
                title: Text(l10n.settingsThemeLight),
              ),
              RadioListTile<AppThemeMode>(
                key: const Key('onboarding_theme_dark'),
                value: AppThemeMode.dark,
                title: Text(l10n.settingsThemeDark),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          key: const Key('onboarding_high_contrast_switch'),
          value: settings.highContrast,
          title: Text(l10n.settingsHighContrast),
          subtitle: Text(l10n.settingsHighContrastDescription),
          onChanged: (value) => widget.controller.setHighContrast(value),
        ),
      ],
    );
  }

  Widget _buildFontStep(
    AppLocalizations l10n,
    ThemeData theme,
    AppSettings settings,
  ) {
    final points = settings.fontSizePt.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.onboardingFontTitle,
            style: theme.textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Text(l10n.onboardingFontSubtitle, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        Text(
          l10n.settingsFontSizeValue(points),
          style: theme.textTheme.titleMedium,
        ),
        Slider(
          key: const Key('onboarding_font_slider'),
          min: AppSettings.minFontSizePt,
          max: AppSettings.maxFontSizePt,
          divisions: (AppSettings.maxFontSizePt - AppSettings.minFontSizePt)
              .round(),
          value: settings.fontSizePt,
          label: l10n.settingsFontSizeValue(points),
          semanticFormatterCallback: (value) =>
              l10n.settingsFontSizeValue(value.round()),
          onChanged: (value) => widget.controller.setFontSizePt(value),
        ),
      ],
    );
  }
}
