// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Dalil Lite'**
  String get appTitle;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get commonNext;

  /// No description provided for @commonSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get commonSkip;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get commonRename;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @commonOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get commonOpen;

  /// No description provided for @commonFinish.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get commonFinish;

  /// No description provided for @commonClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get commonClear;

  /// No description provided for @onboardingStepProgress.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String onboardingStepProgress(int step, int total);

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Dalil Lite'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Accessible offline PDF reader for Arabic and English documents.'**
  String get onboardingWelcomeSubtitle;

  /// No description provided for @onboardingLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get onboardingLanguageTitle;

  /// No description provided for @onboardingLanguageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose the interface language. Document paragraphs always keep their own direction.'**
  String get onboardingLanguageSubtitle;

  /// No description provided for @onboardingThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Theme & High-Contrast'**
  String get onboardingThemeTitle;

  /// No description provided for @onboardingThemeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a theme and optional high contrast for comfortable reading.'**
  String get onboardingThemeSubtitle;

  /// No description provided for @onboardingFontTitle.
  ///
  /// In en, this message translates to:
  /// **'Reader Font Size'**
  String get onboardingFontTitle;

  /// No description provided for @onboardingFontSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set the text size for PDF pages. Controls scale independently.'**
  String get onboardingFontSubtitle;

  /// No description provided for @onboardingPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Live reading preview'**
  String get onboardingPreviewLabel;

  /// No description provided for @onboardingPreviewEnglish.
  ///
  /// In en, this message translates to:
  /// **'Dalil Lite reads English and Arabic documents offline.'**
  String get onboardingPreviewEnglish;

  /// No description provided for @onboardingPreviewArabic.
  ///
  /// In en, this message translates to:
  /// **'يَقْرَأُ دَلِيلٌ الْمُسْتَنَدَاتِ الْعَرَبِيَّةَ بِالتَّشْكِيلِ دُونَ اتِّصَالٍ.'**
  String get onboardingPreviewArabic;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsLanguageSection.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageSection;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system language'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLanguageEnglish;

  /// No description provided for @settingsLanguageArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية (Arabic)'**
  String get settingsLanguageArabic;

  /// No description provided for @settingsThemeSection.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsThemeSection;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsHighContrast.
  ///
  /// In en, this message translates to:
  /// **'High contrast'**
  String get settingsHighContrast;

  /// No description provided for @settingsHighContrastDescription.
  ///
  /// In en, this message translates to:
  /// **'Increase foreground, border, and focus contrast.'**
  String get settingsHighContrastDescription;

  /// No description provided for @settingsFontSizeSection.
  ///
  /// In en, this message translates to:
  /// **'Reader font size'**
  String get settingsFontSizeSection;

  /// No description provided for @settingsFontSizeValue.
  ///
  /// In en, this message translates to:
  /// **'{points} pt'**
  String settingsFontSizeValue(int points);

  /// No description provided for @settingsOcrSection.
  ///
  /// In en, this message translates to:
  /// **'Offline OCR'**
  String get settingsOcrSection;

  /// No description provided for @settingsAutoOcrEmptyPages.
  ///
  /// In en, this message translates to:
  /// **'Auto-OCR empty pages'**
  String get settingsAutoOcrEmptyPages;

  /// No description provided for @settingsAutoOcrDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically run offline OCR when opening a page with no embedded text (coming in Milestone M2).'**
  String get settingsAutoOcrDescription;

  /// No description provided for @settingsVoiceSelectionNote.
  ///
  /// In en, this message translates to:
  /// **'Screen reader note: NVDA and TalkBack do not switch voices automatically between Arabic and English. Select an Arabic-capable voice when reading Arabic documents.'**
  String get settingsVoiceSelectionNote;

  /// No description provided for @libraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get libraryTitle;

  /// No description provided for @libraryImportButton.
  ///
  /// In en, this message translates to:
  /// **'Import PDF'**
  String get libraryImportButton;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your library is empty'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Import one or more PDF files from your device to start reading offline.'**
  String get libraryEmptyBody;

  /// No description provided for @librarySearchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search library'**
  String get librarySearchLabel;

  /// No description provided for @librarySearchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No documents match your search.'**
  String get librarySearchNoMatches;

  /// No description provided for @libraryPageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}'**
  String libraryPageCount(int count);

  /// No description provided for @libraryPageCountUnknown.
  ///
  /// In en, this message translates to:
  /// **'Page count unknown'**
  String get libraryPageCountUnknown;

  /// No description provided for @libraryAddedOn.
  ///
  /// In en, this message translates to:
  /// **'Added {date}'**
  String libraryAddedOn(String date);

  /// No description provided for @libraryDocumentActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {title}'**
  String libraryDocumentActions(String title);

  /// No description provided for @libraryAlreadyInLibrary.
  ///
  /// In en, this message translates to:
  /// **'Already in library: {title}'**
  String libraryAlreadyInLibrary(String title);

  /// No description provided for @libraryImportSingleSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported {title}'**
  String libraryImportSingleSuccess(String title);

  /// No description provided for @libraryImportBatchSummary.
  ///
  /// In en, this message translates to:
  /// **'Import complete: {imported} imported, {duplicates} already in library, {failed} failed.'**
  String libraryImportBatchSummary(int imported, int duplicates, int failed);

  /// No description provided for @libraryImportFailedFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Could not import {fileName}: file exceeds the 200 MB limit.'**
  String libraryImportFailedFileTooLarge(String fileName);

  /// No description provided for @libraryImportFailedInvalidPdf.
  ///
  /// In en, this message translates to:
  /// **'Could not import {fileName}: file is corrupt or has no readable pages.'**
  String libraryImportFailedInvalidPdf(String fileName);

  /// No description provided for @libraryImportFailedGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not import {fileName}.'**
  String libraryImportFailedGeneric(String fileName);

  /// No description provided for @libraryRenameDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename document'**
  String get libraryRenameDialogTitle;

  /// No description provided for @libraryRenameFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Document title'**
  String get libraryRenameFieldLabel;

  /// No description provided for @libraryRenameBlankError.
  ///
  /// In en, this message translates to:
  /// **'Title cannot be blank.'**
  String get libraryRenameBlankError;

  /// No description provided for @libraryRenamedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Renamed to {title}'**
  String libraryRenamedAnnouncement(String title);

  /// No description provided for @libraryDeleteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete document'**
  String get libraryDeleteDialogTitle;

  /// No description provided for @libraryDeleteDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\"? This removes the local PDF copy, reading position, bookmarks, cached OCR text, and any saved password.'**
  String libraryDeleteDialogBody(String title);

  /// No description provided for @libraryDeletedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Deleted {title}'**
  String libraryDeletedAnnouncement(String title);

  /// No description provided for @missingDocumentTitle.
  ///
  /// In en, this message translates to:
  /// **'Document file missing'**
  String get missingDocumentTitle;

  /// No description provided for @missingDocumentBody.
  ///
  /// In en, this message translates to:
  /// **'The local PDF copy for \"{title}\" could not be found on this device.'**
  String missingDocumentBody(String title);

  /// No description provided for @missingDocumentRemoveButton.
  ///
  /// In en, this message translates to:
  /// **'Remove from library'**
  String get missingDocumentRemoveButton;

  /// No description provided for @missingDocumentBackButton.
  ///
  /// In en, this message translates to:
  /// **'Back to library'**
  String get missingDocumentBackButton;

  /// No description provided for @passwordDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Password required'**
  String get passwordDialogTitle;

  /// No description provided for @passwordDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the password to open \"{title}\".'**
  String passwordDialogBody(String title);

  /// No description provided for @passwordFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'PDF password'**
  String get passwordFieldLabel;

  /// No description provided for @passwordRememberCheckbox.
  ///
  /// In en, this message translates to:
  /// **'Remember password'**
  String get passwordRememberCheckbox;

  /// No description provided for @passwordRememberDisclosure.
  ///
  /// In en, this message translates to:
  /// **'When checked, the password is saved securely on this device and enables saving page count, reading position, bookmarks, and cached OCR locally. When unchecked, everything stays in memory only until you close this document.'**
  String get passwordRememberDisclosure;

  /// No description provided for @passwordWrongError.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password. Please try again.'**
  String get passwordWrongError;

  /// No description provided for @passwordBlankError.
  ///
  /// In en, this message translates to:
  /// **'Enter a password.'**
  String get passwordBlankError;

  /// No description provided for @passwordOpenButton.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get passwordOpenButton;

  /// No description provided for @forgetPasswordMenuLabel.
  ///
  /// In en, this message translates to:
  /// **'Forget saved password'**
  String get forgetPasswordMenuLabel;

  /// No description provided for @forgetPasswordDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget saved password'**
  String get forgetPasswordDialogTitle;

  /// No description provided for @forgetPasswordDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Remove the saved password and immediately erase persisted page count, reading position, bookmarks, and OCR cache for \"{title}\"? Your current open reading session will remain in memory until you close it.'**
  String forgetPasswordDialogBody(String title);

  /// No description provided for @forgetPasswordConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Forget password'**
  String get forgetPasswordConfirmButton;

  /// No description provided for @forgetPasswordAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Saved password and local data erased. Session is now in memory only.'**
  String get forgetPasswordAnnouncement;

  /// No description provided for @readerBackToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Back to library'**
  String get readerBackToLibrary;

  /// No description provided for @readerPreviousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get readerPreviousPage;

  /// No description provided for @readerNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get readerNextPage;

  /// No description provided for @readerGoToPage.
  ///
  /// In en, this message translates to:
  /// **'Go to page'**
  String get readerGoToPage;

  /// No description provided for @readerPageIndicator.
  ///
  /// In en, this message translates to:
  /// **'Page {current} of {total}'**
  String readerPageIndicator(int current, int total);

  /// No description provided for @readerPageChangedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Page {current} of {total}'**
  String readerPageChangedAnnouncement(int current, int total);

  /// No description provided for @readerFirstPageReached.
  ///
  /// In en, this message translates to:
  /// **'Page 1 of {total}. First page.'**
  String readerFirstPageReached(int total);

  /// No description provided for @readerLastPageReached.
  ///
  /// In en, this message translates to:
  /// **'Page {total} of {total}. Last page.'**
  String readerLastPageReached(int total);

  /// No description provided for @readerMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get readerMoreOptions;

  /// No description provided for @readerCopyPageText.
  ///
  /// In en, this message translates to:
  /// **'Copy page text'**
  String get readerCopyPageText;

  /// No description provided for @readerCopiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get readerCopiedToClipboard;

  /// No description provided for @readerEmptyPageMessage.
  ///
  /// In en, this message translates to:
  /// **'This page has no text.'**
  String get readerEmptyPageMessage;

  /// No description provided for @readerOcrFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'No readable text was found on this page.'**
  String get readerOcrFailedMessage;

  /// No description provided for @readerLoadingPage.
  ///
  /// In en, this message translates to:
  /// **'Loading page...'**
  String get readerLoadingPage;

  /// No description provided for @readerParagraphLabel.
  ///
  /// In en, this message translates to:
  /// **'Paragraph {index}'**
  String readerParagraphLabel(int index);

  /// No description provided for @goToPageDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to page'**
  String get goToPageDialogTitle;

  /// No description provided for @goToPageFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Page number (1 to {total})'**
  String goToPageFieldLabel(int total);

  /// No description provided for @goToPageInvalidError.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number between 1 and {total}.'**
  String goToPageInvalidError(int total);

  /// No description provided for @goToPageSubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get goToPageSubmitButton;

  /// No description provided for @bookmarksTitle.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarksTitle;

  /// No description provided for @bookmarksOpenButton.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarksOpenButton;

  /// No description provided for @bookmarksAddButton.
  ///
  /// In en, this message translates to:
  /// **'Add bookmark for page {page}'**
  String bookmarksAddButton(int page);

  /// No description provided for @bookmarksLabelField.
  ///
  /// In en, this message translates to:
  /// **'Bookmark label (optional)'**
  String get bookmarksLabelField;

  /// No description provided for @bookmarksDefaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String bookmarksDefaultLabel(int page);

  /// No description provided for @bookmarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet.'**
  String get bookmarksEmpty;

  /// No description provided for @bookmarksAddedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Bookmark added: {label}'**
  String bookmarksAddedAnnouncement(String label);

  /// No description provided for @bookmarksRenameDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename bookmark'**
  String get bookmarksRenameDialogTitle;

  /// No description provided for @bookmarksRenameFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Bookmark label'**
  String get bookmarksRenameFieldLabel;

  /// No description provided for @bookmarksRenameBlankError.
  ///
  /// In en, this message translates to:
  /// **'Bookmark label cannot be blank.'**
  String get bookmarksRenameBlankError;

  /// No description provided for @bookmarksRenamedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Bookmark renamed to {label}'**
  String bookmarksRenamedAnnouncement(String label);

  /// No description provided for @bookmarksDeletedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Bookmark deleted'**
  String get bookmarksDeletedAnnouncement;

  /// No description provided for @bookmarksJumpTo.
  ///
  /// In en, this message translates to:
  /// **'Jump to {label}, page {page}'**
  String bookmarksJumpTo(String label, int page);

  /// No description provided for @findOnPageButton.
  ///
  /// In en, this message translates to:
  /// **'Find on current page'**
  String get findOnPageButton;

  /// No description provided for @findOnPageFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Find on current page'**
  String get findOnPageFieldLabel;

  /// No description provided for @findPreviousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get findPreviousMatch;

  /// No description provided for @findNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get findNextMatch;

  /// No description provided for @findMatchCounter.
  ///
  /// In en, this message translates to:
  /// **'Match {current} of {total}'**
  String findMatchCounter(int current, int total);

  /// No description provided for @findNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches on this page'**
  String get findNoMatches;

  /// No description provided for @searchDocumentTitle.
  ///
  /// In en, this message translates to:
  /// **'Search whole document'**
  String get searchDocumentTitle;

  /// No description provided for @searchDocumentButton.
  ///
  /// In en, this message translates to:
  /// **'Search whole document'**
  String get searchDocumentButton;

  /// No description provided for @searchDocumentFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Search text'**
  String get searchDocumentFieldLabel;

  /// No description provided for @searchDocumentStartButton.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchDocumentStartButton;

  /// No description provided for @searchDocumentCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel search'**
  String get searchDocumentCancelButton;

  /// No description provided for @searchDocumentStartedAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Searching document...'**
  String get searchDocumentStartedAnnouncement;

  /// No description provided for @searchDocumentCancelledAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Search cancelled.'**
  String get searchDocumentCancelledAnnouncement;

  /// No description provided for @searchDocumentSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No matches found} =1{1 match found} other{{count} matches found}}.'**
  String searchDocumentSummary(int count);

  /// No description provided for @searchDocumentSummaryWithSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No matches found} =1{1 match found} other{{count} matches found}}. {skipped, plural, =1{1 scanned page skipped} other{{skipped} scanned pages skipped}}.'**
  String searchDocumentSummaryWithSkipped(int count, int skipped);

  /// No description provided for @searchDocumentResultItem.
  ///
  /// In en, this message translates to:
  /// **'Page {page}, paragraph {paragraph}: {snippet}'**
  String searchDocumentResultItem(int page, int paragraph, String snippet);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
