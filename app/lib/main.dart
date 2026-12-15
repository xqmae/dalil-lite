import 'package:dalil_lite/smoke_sample_pdf.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

typedef PdfPageCountOpener = Future<int> Function({String? filePath});
typedef AccessibilityAnnouncer = Future<void> Function(
  BuildContext context,
  String message,
  TextDirection textDirection,
);

const _sampleEnglishParagraph =
    'English paragraph: Dalil Lite reads digital and scanned study documents offline.';
const _sampleArabicParagraph =
    'فِقْرَةٌ عَرَبِيَّةٌ: يَقْرَأُ دَلِيلُ القِرَاءَةِ النُّصُوصَ بِالتَّشْكِيلِ الكَامِلِ دُونَ قَصٍّ.';
const _sampleMixedParagraph =
    'يَسْتَخْدِمُ بَرْنَامَجُ Dalil Lite الإِصْدَارَ 1.0 لِقِرَاءَةِ مَلَفَّاتِ PDF بِدُونِ إِنْتَرْنِت.';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(const DalilLiteApp());
}

Future<int> _openPdfPageCountWithPdfrx({String? filePath}) async {
  final trimmed = filePath?.trim() ?? '';
  final document = trimmed.isNotEmpty
      ? await PdfDocument.openFile(trimmed)
      : await PdfDocument.openData(
          buildMinimalSamplePdfBytes(),
          sourceName: 'smoke-sample.pdf',
        );
  try {
    return document.pages.length;
  } finally {
    await document.dispose();
  }
}

Future<void> _defaultSendAnnouncement(
  BuildContext context,
  String message,
  TextDirection textDirection,
) {
  return SemanticsService.sendAnnouncement(
    View.of(context),
    message,
    textDirection,
  );
}

class DalilLiteApp extends StatelessWidget {
  const DalilLiteApp({super.key, this.openPdfPageCount, this.sendAnnouncement});

  final PdfPageCountOpener? openPdfPageCount;
  final AccessibilityAnnouncer? sendAnnouncement;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dalil Lite',
      theme: ThemeData(
        fontFamily: 'NotoSansArabic',
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: _Gate1AccessibilityHarness(
        openPdfPageCount: openPdfPageCount ?? _openPdfPageCountWithPdfrx,
        sendAnnouncement: sendAnnouncement ?? _defaultSendAnnouncement,
      ),
    );
  }
}

/// Temporary T-03 Human Gate 1 harness (also retains T-01 PDF smoke check).
/// Replaced by the real Library/Reader/Welcome screens in T-08.
class _Gate1AccessibilityHarness extends StatefulWidget {
  const _Gate1AccessibilityHarness({
    required this.openPdfPageCount,
    required this.sendAnnouncement,
  });

  final PdfPageCountOpener openPdfPageCount;
  final AccessibilityAnnouncer sendAnnouncement;

  @override
  State<_Gate1AccessibilityHarness> createState() =>
      _Gate1AccessibilityHarnessState();
}

class _Gate1AccessibilityHarnessState
    extends State<_Gate1AccessibilityHarness> {
  final TextEditingController _readOnlyEnController = TextEditingController(
    text: _sampleEnglishParagraph,
  );
  final TextEditingController _readOnlyArController = TextEditingController(
    text: _sampleArabicParagraph,
  );
  final _LocaleTaggedTextController _taggedArController =
      _LocaleTaggedTextController(text: _sampleArabicParagraph);
  final _LocaleTaggedTextController _taggedEnController =
      _LocaleTaggedTextController(text: _sampleEnglishParagraph);
  final _LocaleTaggedTextController _taggedMixedController =
      _LocaleTaggedTextController(text: _sampleMixedParagraph);
  final TextEditingController _editableController = TextEditingController();
  final TextEditingController _pdfPathController = TextEditingController();
  final FocusNode _dialogTriggerFocus = FocusNode(
    debugLabel: 'Open autofocused dialog',
  );

  int _liveRegionCount = 0;
  String _liveRegionText = 'Live region idle.';

  int _explicitAnnouncementCount = 0;
  String _explicitAnnouncementText = 'Explicit announcement idle.';

  String _dialogStatus = 'Dialog has not been opened yet.';

  bool _isLoadingPdf = false;
  String _pdfStatusMessage = 'Ready to open a sample PDF.';

  static const _paragraphStyle = TextStyle(
    fontFamily: 'NotoSansArabic',
    fontSize: 20,
    height: 1.8,
  );

  @override
  void dispose() {
    _readOnlyEnController.dispose();
    _readOnlyArController.dispose();
    _taggedArController.dispose();
    _taggedEnController.dispose();
    _taggedMixedController.dispose();
    _editableController.dispose();
    _pdfPathController.dispose();
    _dialogTriggerFocus.dispose();
    super.dispose();
  }

  void _triggerLiveRegion() {
    setState(() {
      _liveRegionCount += 1;
      final pageNumber = ((_liveRegionCount - 1) % 5) + 1;
      _liveRegionText =
          'Live region update $_liveRegionCount: Page $pageNumber of 5';
    });
  }

  Future<void> _triggerExplicitAnnouncement() async {
    final nextCount = _explicitAnnouncementCount + 1;
    final pageNumber = ((nextCount - 1) % 5) + 1;
    final message = 'Explicit announcement $nextCount: Page $pageNumber of 5';
    setState(() {
      _explicitAnnouncementCount = nextCount;
      _explicitAnnouncementText = message;
    });
    await widget.sendAnnouncement(context, message, TextDirection.ltr);
  }

  Future<void> _openAutofocusedDialog() async {
    final submitted = await showDialog<String>(
      context: context,
      builder: (_) => const _GoToPageTestDialog(),
    );

    if (!mounted) return;
    setState(() {
      final value = submitted?.trim() ?? '';
      _dialogStatus = submitted == null
          ? 'Dialog cancelled. Focus restored to dialog button.'
          : 'Dialog confirmed: "${value.isEmpty ? '(blank)' : value}". Focus restored.';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _dialogTriggerFocus.requestFocus();
      }
    });
  }

  Future<void> _openPdf({String? filePath}) async {
    setState(() {
      _isLoadingPdf = true;
      _pdfStatusMessage = 'Opening PDF...';
    });

    try {
      final pageCount = await widget.openPdfPageCount(filePath: filePath);
      if (!mounted) return;
      setState(() {
        _pdfStatusMessage = 'Pages: $pageCount';
      });
    } catch (error) {
      debugPrint('T-01/T-03 smoke PDF open failed: $error');
      if (!mounted) return;
      setState(() {
        _pdfStatusMessage = 'Failed to open PDF: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingPdf = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dalil Lite')),
      body: SingleChildScrollView(
        key: const Key('harness_scroll'),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Gate 1: NVDA & TalkBack Accessibility Harness (T-03)',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 16),

            // Section 1: Paragraph widget comparison
            const _SectionHeader('1A. Focusable Text widget'),
            const _FocusableTextCandidate(
              label: 'Candidate 1A English text',
              direction: TextDirection.ltr,
              text: _sampleEnglishParagraph,
              style: _paragraphStyle,
            ),
            const SizedBox(height: 8),
            const _FocusableTextCandidate(
              label: 'Candidate 1A Arabic tashkil text',
              direction: TextDirection.rtl,
              text: _sampleArabicParagraph,
              style: _paragraphStyle,
            ),
            const SizedBox(height: 20),

            const _SectionHeader('1B. SelectableText widget'),
            Semantics(
              container: true,
              label: 'Candidate 1B English selectable text',
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  _sampleEnglishParagraph,
                  style: _paragraphStyle,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              container: true,
              label: 'Candidate 1B Arabic tashkil selectable text',
              child: const Directionality(
                textDirection: TextDirection.rtl,
                child: SelectableText(
                  _sampleArabicParagraph,
                  style: _paragraphStyle,
                ),
              ),
            ),
            const SizedBox(height: 20),

            const _SectionHeader('1C. Read-only TextField widget'),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('readonly_en_field'),
                controller: _readOnlyEnController,
                readOnly: true,
                maxLines: null,
                style: _paragraphStyle,
                decoration: const InputDecoration(
                  labelText: 'Candidate 1C English read-only field',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.rtl,
              child: TextField(
                key: const Key('readonly_ar_field'),
                controller: _readOnlyArController,
                readOnly: true,
                maxLines: null,
                style: _paragraphStyle,
                decoration: const InputDecoration(
                  labelText: 'Candidate 1C Arabic tashkil read-only field',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 20),

            const _SectionHeader('1D. Editable TextField widget'),
            TextField(
              key: const Key('editable_test_field'),
              controller: _editableController,
              style: _paragraphStyle,
              decoration: const InputDecoration(
                labelText: 'Editable test input (type English or Arabic)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            const _SectionHeader(
              '1E. Language-tagged read-only TextField (Locale ar/en)',
            ),
            Directionality(
              textDirection: TextDirection.rtl,
              child: TextField(
                key: const Key('tagged_ar_field'),
                controller: _taggedArController,
                readOnly: true,
                maxLines: null,
                style: _paragraphStyle,
                decoration: const InputDecoration(
                  labelText: 'Candidate 1E Arabic tagged Locale(ar)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('tagged_en_field'),
                controller: _taggedEnController,
                readOnly: true,
                maxLines: null,
                style: _paragraphStyle,
                decoration: const InputDecoration(
                  labelText: 'Candidate 1E English tagged Locale(en)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.rtl,
              child: TextField(
                key: const Key('tagged_mixed_field'),
                controller: _taggedMixedController,
                readOnly: true,
                maxLines: null,
                style: _paragraphStyle,
                decoration: const InputDecoration(
                  labelText: 'Candidate 1E Mixed Arabic+English per-run Locale',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              container: true,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Text.rich(
                  key: const Key('tagged_mixed_rich_text'),
                  _buildLocaleTaggedSpan(
                    _sampleMixedParagraph,
                    _paragraphStyle,
                  ),
                ),
              ),
            ),
            const Divider(height: 40),

            // Section 2: Live region & explicit announcements
            const _SectionHeader('2. Single-Announcement Patterns'),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                ElevatedButton(
                  onPressed: _triggerLiveRegion,
                  child: const Text('Trigger liveRegion update'),
                ),
                OutlinedButton(
                  onPressed: _triggerExplicitAnnouncement,
                  child: const Text('Trigger sendAnnouncement'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _liveRegionText,
                style: const TextStyle(fontSize: 18),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _explicitAnnouncementText,
              style: const TextStyle(fontSize: 18),
            ),
            const Divider(height: 40),

            // Section 3: Autofocused AlertDialog & focus restoration
            const _SectionHeader(
              '3. Autofocused AlertDialog & Focus Restoration',
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ElevatedButton(
                focusNode: _dialogTriggerFocus,
                onPressed: _openAutofocusedDialog,
                child: const Text('Open autofocused dialog'),
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(_dialogStatus, style: const TextStyle(fontSize: 18)),
            ),
            const Divider(height: 40),

            // Section 4: Deferred T-01 PDF smoke check
            const _SectionHeader('4. PDF Engine Smoke Check (T-01)'),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ElevatedButton(
                onPressed: _isLoadingPdf ? null : () => _openPdf(),
                child: const Text('Open built-in sample PDF'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('pdf_path_field'),
              controller: _pdfPathController,
              enabled: !_isLoadingPdf,
              decoration: const InputDecoration(
                labelText: 'Local PDF file path (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: _isLoadingPdf
                    ? null
                    : () => _openPdf(filePath: _pdfPathController.text),
                child: const Text('Open PDF from path'),
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _pdfStatusMessage,
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoToPageTestDialog extends StatefulWidget {
  const _GoToPageTestDialog();

  @override
  State<_GoToPageTestDialog> createState() => _GoToPageTestDialogState();
}

class _GoToPageTestDialogState extends State<_GoToPageTestDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Go to page (Dialog test)'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Page number',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _FocusableTextCandidate extends StatefulWidget {
  const _FocusableTextCandidate({
    required this.label,
    required this.direction,
    required this.text,
    required this.style,
  });

  final String label;
  final TextDirection direction;
  final String text;
  final TextStyle style;

  @override
  State<_FocusableTextCandidate> createState() =>
      _FocusableTextCandidateState();
}

class _FocusableTextCandidateState extends State<_FocusableTextCandidate> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) => setState(() => _hasFocus = focused),
      child: Semantics(
        container: true,
        focused: _hasFocus,
        readOnly: true,
        label: '${widget.label}: ${widget.text}',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(
                color: _hasFocus ? Colors.indigo : Colors.grey,
                width: _hasFocus ? 2.5 : 1,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Directionality(
              textDirection: widget.direction,
              child: Text(widget.text, style: widget.style),
            ),
          ),
        ),
      ),
    );
  }
}

final RegExp _arabicRunPattern = RegExp(
  r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]+',
);
final RegExp _latinRunPattern = RegExp(r'[A-Za-z]+');

/// Tags Arabic runs with `Locale('ar')` and Latin runs with `Locale('en')`
/// so `RenderEditable` / `Text.rich` emit `LocaleStringAttribute` spans.
TextSpan _buildLocaleTaggedSpan(String text, TextStyle? style) {
  if (text.isEmpty) {
    return TextSpan(style: style, text: text);
  }

  final children = <TextSpan>[];
  var cursor = 0;
  Locale? currentLocale;
  var runStart = 0;

  void flush(int end) {
    if (end <= runStart) return;
    children.add(
      TextSpan(text: text.substring(runStart, end), locale: currentLocale),
    );
    runStart = end;
  }

  while (cursor < text.length) {
    final char = text[cursor];
    Locale? detected;
    if (_arabicRunPattern.hasMatch(char)) {
      detected = const Locale('ar');
    } else if (_latinRunPattern.hasMatch(char)) {
      detected = const Locale('en');
    }

    if (detected != null && detected != currentLocale) {
      if (currentLocale != null) {
        flush(cursor);
      }
      currentLocale = detected;
    }
    cursor += 1;
  }
  flush(text.length);

  return TextSpan(style: style, children: children);
}

class _LocaleTaggedTextController extends TextEditingController {
  _LocaleTaggedTextController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return _buildLocaleTaggedSpan(text, style);
  }
}
