// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Dalil Lite';

  @override
  String get commonBack => 'Back';

  @override
  String get commonNext => 'Next';

  @override
  String get commonSkip => 'Skip';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonRename => 'Rename';

  @override
  String get commonClose => 'Close';

  @override
  String get commonOpen => 'Open';

  @override
  String get commonFinish => 'Get started';

  @override
  String get commonClear => 'Clear';

  @override
  String onboardingStepProgress(int step, int total) {
    return 'Step $step of $total';
  }

  @override
  String get onboardingWelcomeTitle => 'Welcome to Dalil Lite';

  @override
  String get onboardingWelcomeSubtitle =>
      'Accessible offline PDF reader for Arabic and English documents.';

  @override
  String get onboardingLanguageTitle => 'Language';

  @override
  String get onboardingLanguageSubtitle =>
      'Choose the interface language. Document paragraphs always keep their own direction.';

  @override
  String get onboardingThemeTitle => 'Theme & High-Contrast';

  @override
  String get onboardingThemeSubtitle =>
      'Choose a theme and optional high contrast for comfortable reading.';

  @override
  String get onboardingFontTitle => 'Reader Font Size';

  @override
  String get onboardingFontSubtitle =>
      'Set the text size for PDF pages. Controls scale independently.';

  @override
  String get onboardingPreviewLabel => 'Live reading preview';

  @override
  String get onboardingPreviewEnglish =>
      'Dalil Lite reads English and Arabic documents offline.';

  @override
  String get onboardingPreviewArabic =>
      'يَقْرَأُ دَلِيلٌ الْمُسْتَنَدَاتِ الْعَرَبِيَّةَ بِالتَّشْكِيلِ دُونَ اتِّصَالٍ.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLanguageSection => 'Language';

  @override
  String get settingsLanguageSystem => 'Follow system language';

  @override
  String get settingsLanguageEnglish => 'English';

  @override
  String get settingsLanguageArabic => 'العربية (Arabic)';

  @override
  String get settingsThemeSection => 'Theme';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsHighContrast => 'High contrast';

  @override
  String get settingsHighContrastDescription =>
      'Increase foreground, border, and focus contrast.';

  @override
  String get settingsFontSizeSection => 'Reader font size';

  @override
  String settingsFontSizeValue(int points) {
    return '$points pt';
  }

  @override
  String get settingsOcrSection => 'Offline OCR';

  @override
  String get settingsAutoOcrEmptyPages => 'Auto-OCR empty pages';

  @override
  String get settingsAutoOcrDescription =>
      'Automatically run offline OCR when opening a page with no embedded text (coming in Milestone M2).';

  @override
  String get settingsVoiceSelectionNote =>
      'Screen reader note: NVDA and TalkBack do not switch voices automatically between Arabic and English. Select an Arabic-capable voice when reading Arabic documents.';

  @override
  String get libraryTitle => 'Library';

  @override
  String get libraryImportButton => 'Import PDF';

  @override
  String get libraryEmptyTitle => 'Your library is empty';

  @override
  String get libraryEmptyBody =>
      'Import one or more PDF files from your device to start reading offline.';

  @override
  String get librarySearchLabel => 'Search library';

  @override
  String get librarySearchNoMatches => 'No documents match your search.';

  @override
  String libraryPageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String get libraryPageCountUnknown => 'Page count unknown';

  @override
  String libraryAddedOn(String date) {
    return 'Added $date';
  }

  @override
  String libraryDocumentActions(String title) {
    return 'Actions for $title';
  }

  @override
  String libraryAlreadyInLibrary(String title) {
    return 'Already in library: $title';
  }

  @override
  String libraryImportSingleSuccess(String title) {
    return 'Imported $title';
  }

  @override
  String libraryImportBatchSummary(int imported, int duplicates, int failed) {
    return 'Import complete: $imported imported, $duplicates already in library, $failed failed.';
  }

  @override
  String libraryImportFailedFileTooLarge(String fileName) {
    return 'Could not import $fileName: file exceeds the 200 MB limit.';
  }

  @override
  String libraryImportFailedInvalidPdf(String fileName) {
    return 'Could not import $fileName: file is corrupt or has no readable pages.';
  }

  @override
  String libraryImportFailedGeneric(String fileName) {
    return 'Could not import $fileName.';
  }

  @override
  String get libraryRenameDialogTitle => 'Rename document';

  @override
  String get libraryRenameFieldLabel => 'Document title';

  @override
  String get libraryRenameBlankError => 'Title cannot be blank.';

  @override
  String libraryRenamedAnnouncement(String title) {
    return 'Renamed to $title';
  }

  @override
  String get libraryDeleteDialogTitle => 'Delete document';

  @override
  String libraryDeleteDialogBody(String title) {
    return 'Delete \"$title\"? This removes the local PDF copy, reading position, bookmarks, cached OCR text, and any saved password.';
  }

  @override
  String libraryDeletedAnnouncement(String title) {
    return 'Deleted $title';
  }

  @override
  String get missingDocumentTitle => 'Document file missing';

  @override
  String missingDocumentBody(String title) {
    return 'The local PDF copy for \"$title\" could not be found on this device.';
  }

  @override
  String get missingDocumentRemoveButton => 'Remove from library';

  @override
  String get missingDocumentBackButton => 'Back to library';

  @override
  String get passwordDialogTitle => 'Password required';

  @override
  String passwordDialogBody(String title) {
    return 'Enter the password to open \"$title\".';
  }

  @override
  String get passwordFieldLabel => 'PDF password';

  @override
  String get passwordRememberCheckbox => 'Remember password';

  @override
  String get passwordRememberDisclosure =>
      'When checked, the password is saved securely on this device and enables saving page count, reading position, bookmarks, and cached OCR locally. When unchecked, everything stays in memory only until you close this document.';

  @override
  String get passwordWrongError => 'Incorrect password. Please try again.';

  @override
  String get passwordBlankError => 'Enter a password.';

  @override
  String get passwordOpenButton => 'Unlock';

  @override
  String get forgetPasswordMenuLabel => 'Forget saved password';

  @override
  String get forgetPasswordDialogTitle => 'Forget saved password';

  @override
  String forgetPasswordDialogBody(String title) {
    return 'Remove the saved password and immediately erase persisted page count, reading position, bookmarks, and OCR cache for \"$title\"? Your current open reading session will remain in memory until you close it.';
  }

  @override
  String get forgetPasswordConfirmButton => 'Forget password';

  @override
  String get forgetPasswordAnnouncement =>
      'Saved password and local data erased. Session is now in memory only.';

  @override
  String get readerBackToLibrary => 'Back to library';

  @override
  String get readerPreviousPage => 'Previous page';

  @override
  String get readerNextPage => 'Next page';

  @override
  String get readerGoToPage => 'Go to page';

  @override
  String readerPageIndicator(int current, int total) {
    return 'Page $current of $total';
  }

  @override
  String readerPageChangedAnnouncement(int current, int total) {
    return 'Page $current of $total';
  }

  @override
  String readerFirstPageReached(int total) {
    return 'Page 1 of $total. First page.';
  }

  @override
  String readerLastPageReached(int total) {
    return 'Page $total of $total. Last page.';
  }

  @override
  String get readerMoreOptions => 'More options';

  @override
  String get readerCopyPageText => 'Copy page text';

  @override
  String get readerCopiedToClipboard => 'Copied to clipboard';

  @override
  String get readerEmptyPageMessage => 'This page has no text.';

  @override
  String get readerOcrFailedMessage =>
      'No readable text was found on this page.';

  @override
  String get readerLoadingPage => 'Loading page...';

  @override
  String readerParagraphLabel(int index) {
    return 'Paragraph $index';
  }

  @override
  String get goToPageDialogTitle => 'Go to page';

  @override
  String goToPageFieldLabel(int total) {
    return 'Page number (1 to $total)';
  }

  @override
  String goToPageInvalidError(int total) {
    return 'Enter a whole number between 1 and $total.';
  }

  @override
  String get goToPageSubmitButton => 'Go';

  @override
  String get bookmarksTitle => 'Bookmarks';

  @override
  String get bookmarksOpenButton => 'Bookmarks';

  @override
  String bookmarksAddButton(int page) {
    return 'Add bookmark for page $page';
  }

  @override
  String get bookmarksLabelField => 'Bookmark label (optional)';

  @override
  String bookmarksDefaultLabel(int page) {
    return 'Page $page';
  }

  @override
  String get bookmarksEmpty => 'No bookmarks yet.';

  @override
  String bookmarksAddedAnnouncement(String label) {
    return 'Bookmark added: $label';
  }

  @override
  String get bookmarksRenameDialogTitle => 'Rename bookmark';

  @override
  String get bookmarksRenameFieldLabel => 'Bookmark label';

  @override
  String get bookmarksRenameBlankError => 'Bookmark label cannot be blank.';

  @override
  String bookmarksRenamedAnnouncement(String label) {
    return 'Bookmark renamed to $label';
  }

  @override
  String get bookmarksDeletedAnnouncement => 'Bookmark deleted';

  @override
  String bookmarksJumpTo(String label, int page) {
    return 'Jump to $label, page $page';
  }

  @override
  String get findOnPageButton => 'Find on current page';

  @override
  String get findOnPageFieldLabel => 'Find on current page';

  @override
  String get findPreviousMatch => 'Previous match';

  @override
  String get findNextMatch => 'Next match';

  @override
  String findMatchCounter(int current, int total) {
    return 'Match $current of $total';
  }

  @override
  String get findNoMatches => 'No matches on this page';

  @override
  String get searchDocumentTitle => 'Search whole document';

  @override
  String get searchDocumentButton => 'Search whole document';

  @override
  String get searchDocumentFieldLabel => 'Search text';

  @override
  String get searchDocumentStartButton => 'Search';

  @override
  String get searchDocumentCancelButton => 'Cancel search';

  @override
  String get searchDocumentStartedAnnouncement => 'Searching document...';

  @override
  String get searchDocumentCancelledAnnouncement => 'Search cancelled.';

  @override
  String searchDocumentSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches found',
      one: '1 match found',
      zero: 'No matches found',
    );
    return '$_temp0.';
  }

  @override
  String searchDocumentSummaryWithSkipped(int count, int skipped) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches found',
      one: '1 match found',
      zero: 'No matches found',
    );
    String _temp1 = intl.Intl.pluralLogic(
      skipped,
      locale: localeName,
      other: '$skipped scanned pages skipped',
      one: '1 scanned page skipped',
    );
    return '$_temp0. $_temp1.';
  }

  @override
  String searchDocumentResultItem(int page, int paragraph, String snippet) {
    return 'Page $page, paragraph $paragraph: $snippet';
  }
}
