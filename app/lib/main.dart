import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'library/document_library.dart';
import 'session/pdfrx_pdf_backend.dart';
import 'ui/app.dart';
import 'ui/state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();

  final appSupportDir = await getApplicationSupportDirectory();
  final library = await DocumentLibrary.open(
    rootDir: appSupportDir,
    pdfBackend: PdfrxPdfBackend(),
  );
  final controller = AppController(library: library);
  await controller.initialize();

  runApp(DalilLiteApp(controller: controller));
}
