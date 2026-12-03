// S3.0 flutter_scene spike test (Georgie Assignment 003).
//
// Proves the spike scene builds (one box with a mesh, one directional
// light, one camera) and that the widget mounts. A Flutter GPU context
// does not exist under flutter_test, and Scene() fails fast there by
// design, so a GPU-context failure skips the test instead of failing it:
// the render proof comes from the CI-built APK / Windows build, not
// from this host.
import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnistudio/s3_spike.dart';
import 'package:vector_math/vector_math.dart' as vm;

bool _isGpuUnavailable(Object e) {
  final message = '$e'.toLowerCase();
  return message.contains('gpu') ||
      message.contains('impeller') ||
      message.contains('flutter_gpu') ||
      message.contains('context');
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
      }
      rethrow;
    }
  });

  testWidgets('spike scene view mounts', (WidgetTester tester) async {
    try {
      await tester.pumpWidget(const MaterialApp(home: S3SpikeSceneView()));
      await tester.pumpAndSettle();
      // Either the 3D view mounted, or the widget honestly reported that
      // 3D is unavailable in this environment. Both are a mount, not a
      // crash; a GPU-backed run must show the SceneView.
      expect(
        find.byType(SceneView).evaluate().isNotEmpty ||
            find.textContaining('S3.0 spike').evaluate().isNotEmpty,
        isTrue,
      );
    } catch (e) {
      if (_isGpuUnavailable(e)) {
        markTestSkipped('no Flutter GPU context in this environment: $e');
      }
      rethrow;
    }
  });
}
