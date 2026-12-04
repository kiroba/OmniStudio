// S3.0 flutter_scene spike (Georgie Assignment 003).
//
// Smallest scene that exercises the vendored flutter_scene 0.24.5:
// one box, one directional light, one perspective camera.
// The vendored engine lives in engine/flutter_scene (PR #18, Nov 30 2026)
// and is referenced as a path dependency, never from pub.
//
// Import note: package:flutter/material.dart is deprecated on Flutter
// 3.50.1 in favour of package:material_ui/material_ui.dart (the official
// Material library, decoupled from the framework). material_ui is a
// direct dep (pubspec, same ^1.11.1 pin omni_core_ui uses) so this import
// resolves on 3.47.9 and 3.50.1 alike.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Builds the spike scene: a 1x1x1 box at the origin, lit by one
/// directional light, viewed by a perspective camera at (0, 2, 5).
///
/// Throws when no usable Flutter GPU context exists (Scene() fails fast
/// there by design); callers that run without a GPU must catch that.
({Scene scene, Node box, PerspectiveCamera camera}) buildS3SpikeScene() {
  final scene = Scene();
  final box = Node(
    name: 'spike-box',
    mesh: Mesh(
      CuboidGeometry(vm.Vector3(1, 1, 1)),
      PhysicallyBasedMaterial(),
    ),
  );
  scene.add(box);
  scene.directionalLight = DirectionalLight(
    direction: vm.Vector3(-0.3, -1.0, -0.2),
    intensity: 3.0,
    castsShadow: true,
  );
  final camera = PerspectiveCamera(
    position: vm.Vector3(0, 2, 5),
    target: vm.Vector3(0, 0, 0),
  );
  return (scene: scene, box: box, camera: camera);
}

/// Renders the spike scene, or a loading / error placeholder when the
/// engine's static resources (or a GPU context) are unavailable.
class S3SpikeSceneView extends StatefulWidget {
  const S3SpikeSceneView({super.key});

  @override
  State<S3SpikeSceneView> createState() => _S3SpikeSceneViewState();
}

class _S3SpikeSceneViewState extends State<S3SpikeSceneView> {
  Scene? _scene;
  PerspectiveCamera? _camera;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await Scene.initializeStaticResources();
      final built = buildS3SpikeScene();
      if (!mounted) return;
      setState(() {
        _scene = built.scene;
        _camera = built.camera;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return Center(child: Text('S3.0 spike: 3D unavailable: $error'));
    }
    final scene = _scene;
    final camera = _camera;
    if (scene == null || camera == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return SceneView(
      scene,
      camera: camera,
      errorBuilder: (context, error, stackTrace) => Center(
        child: Text('S3.0 spike: render failed: $error'),
      ),
    );
  }
}
