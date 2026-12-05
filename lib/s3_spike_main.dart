import 'package:material_ui/material_ui.dart';
import 's3_spike.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(body: S3SpikeSceneView()),
  ));
}
