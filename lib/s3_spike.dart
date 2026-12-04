// S3.0 flutter_scene spike (Assignment 003).
//
// Smallest possible render test: one box, one light, one camera, using
// the vendored flutter_scene 0.24.5 (engine/flutter_scene, absorbed in
// PR #18). No Plaza layout, no Halo art, no S3.2 adapter — out of scope.
//
// Honest-failure design: constructing a Scene (or its SceneView) fails
// fast when no Flutter GPU context exists — that is expected on a plain
// `flutter test` host, where Impeller is not enabled. The widget below
// turns that into a readable error instead of a crash, and the test
// skips instead of failing when there is no GPU context. Render proof
// comes from the CI-built Android debug APK / Windows build, not from
// the test host.
//
// Import note: package:flutter/material.dart is deprecated on Flutter
// 3.50.1 in favour of package:material_ui/material_ui.dart (the official
// Material library, decoupled from the framework). material_ui is a
// direct dep (pubspec, same ^1.11.1 pin omni_core_ui uses) so this import
// resolves on 3.47.9 and 3.50.1 alike.
import 'package:flutter/material.dart';
