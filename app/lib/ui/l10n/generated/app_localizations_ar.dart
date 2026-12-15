// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'دليل لايت';

  @override
  String get commonBack => 'السابق';

  @override
  String get commonNext => 'التالي';

  @override
  String get commonSkip => 'تخطي';

  @override
  String get commonCancel => 'إلغاء';

  @override
  String get commonSave => 'حفظ';

  @override
  String get commonDelete => 'حذف';

  @override
  String get commonRename => 'إعادة التسمية';

  @override
  String get commonClose => 'إغلاق';

  @override
  String get commonOpen => 'فتح';

  @override
  String get commonFinish => 'ابدأ القراءة';

  @override
  String get commonClear => 'مسح';

  @override
  String onboardingStepProgress(int step, int total) {
    return 'الخطوة $step من $total';
  }

  @override
  String get onboardingWelcomeTitle => 'مرحبًا بك في دليل لايت';

  @override
  String get onboardingWelcomeSubtitle =>
      'قارئ ملفات PDF سهل الوصول يعمل دون اتصال للمستندات العربية والإنجليزية.';

  @override
  String get onboardingLanguageTitle => 'اللغة';

  @override
  String get onboardingLanguageSubtitle =>
      'اختر لغة الواجهة. تحافظ فقرات المستند دائمًا على اتجاهها الأصلي.';

  @override
  String get onboardingThemeTitle => 'المظهر والتباين العالي';

  @override
  String get onboardingThemeSubtitle =>
      'اختر المظهر المناسب والتباين العالي لقراءة مريحة.';

  @override
  String get onboardingFontTitle => 'حجم خط القارئ';

  @override
  String get onboardingFontSubtitle =>
      'اضبط حجم نص صفحات المستند بشكل مستقل عن عناصر الواجهة.';

  @override
  String get onboardingPreviewLabel => 'معاينة مباشرة للقراءة';

  @override
  String get onboardingPreviewEnglish =>
      'Dalil Lite reads English and Arabic documents offline.';

  @override
  String get onboardingPreviewArabic =>
      'يَقْرَأُ دَلِيلٌ الْمُسْتَنَدَاتِ الْعَرَبِيَّةَ بِالتَّشْكِيلِ دُونَ اتِّصَالٍ.';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get settingsLanguageSection => 'اللغة';

  @override
  String get settingsLanguageSystem => 'لغة النظام';

  @override
  String get settingsLanguageEnglish => 'English (الإنجليزية)';

  @override
  String get settingsLanguageArabic => 'العربية';

  @override
  String get settingsThemeSection => 'المظهر';

  @override
  String get settingsThemeSystem => 'حسب النظام';

  @override
  String get settingsThemeLight => 'فاتح';

  @override
  String get settingsThemeDark => 'داكن';

  @override
  String get settingsHighContrast => 'تباين عالٍ';

  @override
  String get settingsHighContrastDescription =>
      'زيادة تباين النص والحدود ومؤشر التركيز.';

  @override
  String get settingsFontSizeSection => 'حجم خط القارئ';

  @override
  String settingsFontSizeValue(int points) {
    return '$points نقطة';
  }

  @override
  String get settingsOcrSection => 'التعرّف الضوئي دون اتصال';

  @override
  String get settingsAutoOcrEmptyPages =>
      'التعرّف التلقائي على الصفحات الفارغة';

  @override
  String get settingsAutoOcrDescription =>
      'تشغيل التعرّف الضوئي دون اتصال تلقائيًا عند فتح صفحة بلا نص مدمج (المرحلة الثانية).';

  @override
  String get settingsVoiceSelectionNote =>
      'ملاحظة قارئ الشاشة: لا يبدّل NVDA وTalkBack الصوت تلقائيًا بين العربية والإنجليزية. يرجى اختيار صوت يدعم العربية عند قراءة المستندات العربية.';

  @override
  String get libraryTitle => 'المكتبة';

  @override
  String get libraryImportButton => 'استيراد ملف PDF';

  @override
  String get libraryEmptyTitle => 'مكتبتك فارغة';

  @override
  String get libraryEmptyBody =>
      'استورد ملف PDF واحدًا أو أكثر من جهازك لبدء القراءة دون اتصال.';

  @override
  String get librarySearchLabel => 'البحث في المكتبة';

  @override
  String get librarySearchNoMatches => 'لا توجد مستندات مطابقة لبحثك.';

  @override
  String libraryPageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صفحة',
      few: '$count صفحات',
      two: 'صفحتان',
      one: 'صفحة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get libraryPageCountUnknown => 'عدد الصفحات غير معروف';

  @override
  String libraryAddedOn(String date) {
    return 'أُضيف في $date';
  }

  @override
  String libraryDocumentActions(String title) {
    return 'خيارات $title';
  }

  @override
  String libraryAlreadyInLibrary(String title) {
    return 'موجود بالفعل في المكتبة: $title';
  }

  @override
  String libraryImportSingleSuccess(String title) {
    return 'تم استيراد $title';
  }

  @override
  String libraryImportBatchSummary(int imported, int duplicates, int failed) {
    return 'اكتمل الاستيراد: تم استيراد $imported، موجود بالفعل $duplicates، فشل $failed.';
  }

  @override
  String libraryImportFailedFileTooLarge(String fileName) {
    return 'تعذّر استيراد $fileName: يتجاوز الملف حد 200 ميغابايت.';
  }

  @override
  String libraryImportFailedInvalidPdf(String fileName) {
    return 'تعذّر استيراد $fileName: الملف تالف أو لا يحتوي على صفحات صالحة.';
  }

  @override
  String libraryImportFailedGeneric(String fileName) {
    return 'تعذّر استيراد $fileName.';
  }

  @override
  String get libraryRenameDialogTitle => 'إعادة تسمية المستند';

  @override
  String get libraryRenameFieldLabel => 'عنوان المستند';

  @override
  String get libraryRenameBlankError => 'لا يمكن أن يكون العنوان فارغًا.';

  @override
  String libraryRenamedAnnouncement(String title) {
    return 'تمت إعادة التسمية إلى $title';
  }

  @override
  String get libraryDeleteDialogTitle => 'حذف المستند';

  @override
  String libraryDeleteDialogBody(String title) {
    return 'هل تريد حذف «$title»؟ سيؤدي ذلك إلى إزالة النسخة المحلية وموضع القراءة والإشارات المرجعية ونتائج التعرّف الضوئي وكلمة المرور المحفوظة.';
  }

  @override
  String libraryDeletedAnnouncement(String title) {
    return 'تم حذف $title';
  }

  @override
  String get missingDocumentTitle => 'ملف المستند مفقود';

  @override
  String missingDocumentBody(String title) {
    return 'تعذّر العثور على النسخة المحلية من «$title» على هذا الجهاز.';
  }

  @override
  String get missingDocumentRemoveButton => 'إزالة من المكتبة';

  @override
  String get missingDocumentBackButton => 'العودة إلى المكتبة';

  @override
  String get passwordDialogTitle => 'مطلوب كلمة مرور';

  @override
  String passwordDialogBody(String title) {
    return 'أدخل كلمة المرور لفتح «$title».';
  }

  @override
  String get passwordFieldLabel => 'كلمة مرور ملف PDF';

  @override
  String get passwordRememberCheckbox => 'تذكّر كلمة المرور';

  @override
  String get passwordRememberDisclosure =>
      'عند التفعيل، تُحفظ كلمة المرور بأمان على هذا الجهاز ويتيح ذلك حفظ عدد الصفحات وموضع القراءة والإشارات المرجعية ونتائج التعرّف الضوئي محليًا. وعند التعطيل، تبقى جميع البيانات في الذاكرة فقط حتى إغلاق المستند.';

  @override
  String get passwordWrongError => 'كلمة المرور غير صحيحة. حاول مرة أخرى.';

  @override
  String get passwordBlankError => 'أدخل كلمة المرور.';

  @override
  String get passwordOpenButton => 'فتح';

  @override
  String get forgetPasswordMenuLabel => 'نسيان كلمة المرور المحفوظة';

  @override
  String get forgetPasswordDialogTitle => 'نسيان كلمة المرور المحفوظة';

  @override
  String forgetPasswordDialogBody(String title) {
    return 'هل تريد حذف كلمة المرور المحفوظة ومسح عدد الصفحات وموضع القراءة والإشارات المرجعية ونتائج التعرّف الضوئي المحفوظة لمستند «$title» فورًا؟ ستبقى جلستك الحالية في الذاكرة حتى تغلقها.';
  }

  @override
  String get forgetPasswordConfirmButton => 'نسيان كلمة المرور';

  @override
  String get forgetPasswordAnnouncement =>
      'تم مسح كلمة المرور والبيانات المحلية. الجلسة الحالية في الذاكرة فقط.';

  @override
  String get readerBackToLibrary => 'العودة إلى المكتبة';

  @override
  String get readerPreviousPage => 'الصفحة السابقة';

  @override
  String get readerNextPage => 'الصفحة التالية';

  @override
  String get readerGoToPage => 'الانتقال إلى صفحة';

  @override
  String readerPageIndicator(int current, int total) {
    return 'صفحة $current من $total';
  }

  @override
  String readerPageChangedAnnouncement(int current, int total) {
    return 'صفحة $current من $total';
  }

  @override
  String readerFirstPageReached(int total) {
    return 'صفحة 1 من $total. الصفحة الأولى.';
  }

  @override
  String readerLastPageReached(int total) {
    return 'صفحة $total من $total. الصفحة الأخيرة.';
  }

  @override
  String get readerMoreOptions => 'خيارات إضافية';

  @override
  String get readerCopyPageText => 'نسخ نص الصفحة';

  @override
  String get readerCopiedToClipboard => 'تم النسخ إلى الحافظة';

  @override
  String get readerEmptyPageMessage => 'لا يوجد نص في هذه الصفحة.';

  @override
  String get readerOcrFailedMessage => 'لم يُعثر على نص مقروء في هذه الصفحة.';

  @override
  String get readerLoadingPage => 'جارٍ تحميل الصفحة...';

  @override
  String readerParagraphLabel(int index) {
    return 'الفقرة $index';
  }

  @override
  String get goToPageDialogTitle => 'الانتقال إلى صفحة';

  @override
  String goToPageFieldLabel(int total) {
    return 'رقم الصفحة (من 1 إلى $total)';
  }

  @override
  String goToPageInvalidError(int total) {
    return 'أدخل رقمًا صحيحًا بين 1 و $total.';
  }

  @override
  String get goToPageSubmitButton => 'انتقال';

  @override
  String get bookmarksTitle => 'الإشارات المرجعية';

  @override
  String get bookmarksOpenButton => 'الإشارات المرجعية';

  @override
  String bookmarksAddButton(int page) {
    return 'إضافة إشارة مرجعية للصفحة $page';
  }

  @override
  String get bookmarksLabelField => 'تسمية الإشارة المرجعية (اختياري)';

  @override
  String bookmarksDefaultLabel(int page) {
    return 'صفحة $page';
  }

  @override
  String get bookmarksEmpty => 'لا توجد إشارات مرجعية بعد.';

  @override
  String bookmarksAddedAnnouncement(String label) {
    return 'تمت إضافة إشارة مرجعية: $label';
  }

  @override
  String get bookmarksRenameDialogTitle => 'إعادة تسمية الإشارة المرجعية';

  @override
  String get bookmarksRenameFieldLabel => 'تسمية الإشارة المرجعية';

  @override
  String get bookmarksRenameBlankError => 'لا يمكن أن تكون التسمية فارغة.';

  @override
  String bookmarksRenamedAnnouncement(String label) {
    return 'تمت إعادة تسمية الإشارة المرجعية إلى $label';
  }

  @override
  String get bookmarksDeletedAnnouncement => 'تم حذف الإشارة المرجعية';

  @override
  String bookmarksJumpTo(String label, int page) {
    return 'الانتقال إلى $label، صفحة $page';
  }

  @override
  String get findOnPageButton => 'البحث في الصفحة الحالية';

  @override
  String get findOnPageFieldLabel => 'البحث في الصفحة الحالية';

  @override
  String get findPreviousMatch => 'النتيجة السابقة';

  @override
  String get findNextMatch => 'النتيجة التالية';

  @override
  String findMatchCounter(int current, int total) {
    return 'نتيجة $current من $total';
  }

  @override
  String get findNoMatches => 'لا توجد نتائج في هذه الصفحة';

  @override
  String get searchDocumentTitle => 'البحث في المستند بالكامل';

  @override
  String get searchDocumentButton => 'البحث في المستند بالكامل';

  @override
  String get searchDocumentFieldLabel => 'نص البحث';

  @override
  String get searchDocumentStartButton => 'بحث';

  @override
  String get searchDocumentCancelButton => 'إلغاء البحث';

  @override
  String get searchDocumentStartedAnnouncement => 'جارٍ البحث في المستند...';

  @override
  String get searchDocumentCancelledAnnouncement => 'تم إلغاء البحث.';

  @override
  String searchDocumentSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على $count نتيجة',
      few: 'تم العثور على $count نتائج',
      two: 'تم العثور على نتيجتين',
      one: 'تم العثور على نتيجة واحدة',
      zero: 'لم يُعثر على نتائج',
    );
    return '$_temp0.';
  }

  @override
  String searchDocumentSummaryWithSkipped(int count, int skipped) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على $count نتيجة',
      few: 'تم العثور على $count نتائج',
      two: 'تم العثور على نتيجتين',
      one: 'تم العثور على نتيجة واحدة',
      zero: 'لم يُعثر على نتائج',
    );
    String _temp1 = intl.Intl.pluralLogic(
      skipped,
      locale: localeName,
      other: 'تم تخطي $skipped صفحة ممسوحة ضوئيًا',
      few: 'تم تخطي $skipped صفحات ممسوحة ضوئيًا',
      two: 'تم تخطي صفحتين ممسوحتين ضوئيًا',
      one: 'تم تخطي صفحة ممسوحة ضوئيًا واحدة',
    );
    return '$_temp0. $_temp1.';
  }

  @override
  String searchDocumentResultItem(int page, int paragraph, String snippet) {
    return 'صفحة $page، الفقرة $paragraph: $snippet';
  }
}
