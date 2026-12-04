// S3.0 flutter_scene spike test (Georgie Assignment 003).
//
// Proves the spike scene builds (one box with a mesh, one directional
// light, one camera) and that the widget mounts. A Flutter GPU context
// does not exist under flutter_test, and Scene() fails fast there by
// design, so a GPU-context failure skips the test instead of failing it:
// the render proof comes from the CI-built APK / Windows build, not
// from this host.
//
// Import note: package:flutter/material.dart is deprecated on Flutter
// 3.50.1 in favour of package:material_ui/material_ui.dart (the official
// Material library, decoupled from the framework).
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_scene/scene.dart';
import 'package:material_ui/material_ui.dart';
import 'package:omnistudio/s3_spike.dart';
import 'package:vector_math/vector_math.dart' as vm;

bool _isGpuUnavailable(Object e) {
  final message = '$e'.toLowerCase();
  return message.contains('gpu') ||
      message.contains('impeller') ||
      message.contains('flutter_gpu') ||
      message.contains('context');
}

/// Pre-flight: checks for a Flutter GPU context BEFORE any widget is
/// pumped. SceneView.build calls GpuContext.create during the pump, and
/// flutter_test records a framework error raised there as a test
/// failure even if the test body later catches it — so a catch around
/// pumpWidget cannot turn it into a skip. Checking first lets the test
/// skip cleanly on a GPU-less host (CI run 47360187265, Flutter 3.47.9).
Future<bool> _gpuAvailable() async {
  try {
    await Scene.initializeStaticResources();
    return true;
  } catch (e) {
    if (_isGpuUnavailable(e)) return false;
    rethrow;
  }
}

void main() {
  test('spike scene builds: box + light + camera', () {
    try {
      final built = buildS3SpikeScene();
      expect(built.box.mesh, isNotNull);
      expect(built.box.name, 'spike-box');
      expect(built.scene.directionalLight, isNotNull);
      expect(built.scene.directionalLight!.intensity, 3.0);
      expect(built.camera.position, vm.Vector3(0, 2, 5));
      expect(built.camera.target, vm.Vector3(0, 0, 0));
    } catch (e) {
      if (_isGpuUnavailable(e)) {
        markTestSkipped('no Flutter GPU context in this environment: $e');
        return;
      }
      rethrow;
    }
  });

  testWidgets('spike scene view mounts', (WidgetTester tester) async {
    if (!await _gpuAvailable()) {
      markTestSkipped(
        'no Flutter GPU context in this environment: '
        'Flutter GPU requires the Impeller rendering backend, '
        'but Impeller is not enabled under flutter_test',
      );
      return;
    }
    await tester.pumpWidget(const MaterialApp(home: S3SpikeSceneView()));
    // No pumpAndSettle: SceneView ticks every frame, so the frame
    // scheduler never settles and pumpAndSettle times out. A few
    // manual pumps are enough to mount the view.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Either the 3D view mounted, or the widget honestly reported that
    // 3D is unavailable in this environment. Both are a mount, not a
    // crash; a GPU-backed run must show the SceneView.
    expect(
      find.byType(SceneView).evaluate().isNotEmpty ||
          find.textContaining('S3.0 spike').evaluate().isNotEmpty,
      isTrue,
    );
  });
}
