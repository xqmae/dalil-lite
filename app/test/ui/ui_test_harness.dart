import 'dart:convert';
import 'dart:io';

import 'package:dalil_lite/library/credential_store.dart';
import 'package:dalil_lite/library/document_library.dart';
import 'package:dalil_lite/library/library_models.dart';
import 'package:dalil_lite/session/fake_pdf_backend.dart';
import 'package:dalil_lite/ui/a11y/announcer.dart';
import 'package:dalil_lite/ui/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Pumps across real-time `sqflite_common_ffi` isolate and `dart:io` file-I/O
/// boundaries so multi-step async workflows (import, openDocument, loadPage,
/// searchDocument) finish cleanly inside `testWidgets`.
Future<void> settleIo(WidgetTester tester, {int maxRounds = 60}) async {
  for (var i = 0; i < maxRounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 10));
    final hasProgress =
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
        find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
    if (!hasProgress && i >= 12) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

/// Controllable in-memory picker fake for Phase 3 widget tests.
class FakePdfPickerAdapter implements PdfPickerAdapter {
  List<String> nextPaths = const <String>[];
  int pickCalls = 0;
  int clearTemporaryFilesCalls = 0;

  @override
  Future<List<String>> pickPdfPaths() async {
    pickCalls++;
    return nextPaths;
  }

  @override
  Future<void> clearTemporaryFiles() async {
    clearTemporaryFilesCalls++;
  }
}

/// Self-contained test harness owning a temp directory, real `sqflite_common_ffi`
/// [DocumentLibrary], [FakePdfBackend], [FakeCredentialStore],
/// [FakePdfPickerAdapter], [AppController], and [AppAnnouncer].
class UiTestHarness {
  UiTestHarness._({
    required this.tempDir,
    required this.rootDir,
    required this.sourceDir,
    required this.pdfBackend,
    required this.credentialStore,
    required this.picker,
    required this.library,
    required this.controller,
    required this.announcer,
  });

  final Directory tempDir;
  final Directory rootDir;
  final Directory sourceDir;
  final FakePdfBackend pdfBackend;
  final FakeCredentialStore credentialStore;
  final FakePdfPickerAdapter picker;
  DocumentLibrary library;
  AppController controller;
  final AppAnnouncer announcer;

  static Future<UiTestHarness> create({
    bool onboardingCompleted = true,
    TargetPlatform platform = TargetPlatform.windows,
    int maxImportBytes = DocumentLibrary.defaultMaxImportBytes,
  }) async {
    final tempDir = await Directory.systemTemp.createTemp('dalil_ui_test_');
    final rootDir = await Directory(p.join(tempDir.path, 'app_data')).create();
    final sourceDir = await Directory(p.join(tempDir.path, 'sources')).create();
    final pdfBackend = FakePdfBackend();
    final credentialStore = FakeCredentialStore();
    final picker = FakePdfPickerAdapter();
    final library = await DocumentLibrary.open(
      rootDir: rootDir,
      pdfBackend: pdfBackend,
      credentialStore: credentialStore,
      maxImportBytes: maxImportBytes,
    );
    if (onboardingCompleted) {
      await library.updateSettings(
        const AppSettings(hasCompletedOnboarding: true),
      );
    }
    final controller = AppController(
      library: library,
      picker: picker,
      platformOverride: platform,
    );
    await controller.initialize();
    final announcer = AppAnnouncer(platformOverride: platform);

    return UiTestHarness._(
      tempDir: tempDir,
      rootDir: rootDir,
      sourceDir: sourceDir,
      pdfBackend: pdfBackend,
      credentialStore: credentialStore,
      picker: picker,
      library: library,
      controller: controller,
      announcer: announcer,
    );
  }

  /// Writes a fake PDF file into [sourceDir] and optionally registers its bytes
  /// with [pdfBackend].
  Future<File> writeSourcePdf(
    String fileName,
    String uniqueTag, {
    FakePdfDocumentData? data,
  }) async {
    final bytes = utf8.encode('%PDF-1.7-$uniqueTag');
    if (data != null) {
      pdfBackend.registerBytes(bytes, data);
    }
    final file = File(p.join(sourceDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Reopens SQLite from the same [rootDir] to simulate an app restart.
  Future<AppController> restart({
    TargetPlatform platform = TargetPlatform.windows,
  }) async {
    await library.close();
    library = await DocumentLibrary.open(
      rootDir: rootDir,
      pdfBackend: pdfBackend,
      credentialStore: credentialStore,
    );
    controller = AppController(
      library: library,
      picker: picker,
      platformOverride: platform,
    );
    await controller.initialize();
    return controller;
  }

  Future<void> dispose() async {
    await library.close();
    announcer.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  }
}
