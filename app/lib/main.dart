import 'package:dalil_lite/smoke_sample_pdf.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

typedef PdfPageCountOpener = Future<int> Function({String? filePath});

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

class DalilLiteApp extends StatelessWidget {
  const DalilLiteApp({super.key, this.openPdfPageCount});

  final PdfPageCountOpener? openPdfPageCount;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dalil Lite',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: _PdfSmokeScreen(
        openPdfPageCount: openPdfPageCount ?? _openPdfPageCountWithPdfrx,
      ),
    );
  }
}

/// Temporary T-01 PDF-open smoke harness; evolves in T-03 and is replaced in T-08.
class _PdfSmokeScreen extends StatefulWidget {
  const _PdfSmokeScreen({required this.openPdfPageCount});

  final PdfPageCountOpener openPdfPageCount;

  @override
  State<_PdfSmokeScreen> createState() => _PdfSmokeScreenState();
}

class _PdfSmokeScreenState extends State<_PdfSmokeScreen> {
  final TextEditingController _pathController = TextEditingController();
  bool _isLoading = false;
  String _statusMessage = 'Ready to open a sample PDF.';

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _openPdf({String? filePath}) async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Opening PDF...';
    });

    try {
      final pageCount = await widget.openPdfPageCount(filePath: filePath);
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Pages: $pageCount';
      });
    } catch (error) {
      debugPrint('T-01 smoke PDF open failed: $error');
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Failed to open PDF: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dalil Lite')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'PDF Engine Smoke Check (T-01)',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _isLoading ? null : () => _openPdf(),
              child: const Text('Open built-in sample PDF'),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _pathController,
              enabled: !_isLoading,
              decoration: const InputDecoration(
                labelText: 'Local PDF file path (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _isLoading
                  ? null
                  : () => _openPdf(filePath: _pathController.text),
              child: const Text('Open PDF from path'),
            ),
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              child: Text(_statusMessage, style: const TextStyle(fontSize: 18)),
            ),
          ],
        ),
      ),
    );
  }
}
