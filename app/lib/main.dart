import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const DalilLiteApp());
}

class DalilLiteApp extends StatelessWidget {
  const DalilLiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dalil Lite',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: const Scaffold(body: Center(child: Text('Dalil Lite'))),
    );
  }
}
