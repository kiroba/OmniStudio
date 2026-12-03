// S3.0 spike (Georgie Assignment 003): build hook for the vendored
// flutter_scene engine. Even with zero scene assets, the hook compiles
// the engine's own shader bundles into flutter_scene_generated/
// (see engine/README.md). Without it, nothing renders.
import 'package:flutter_scene/build_hooks.dart';
import 'package:hooks/hooks.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    buildScenes(buildInput: input, buildOutput: output);
    await buildMaterials(buildInput: input, buildOutput: output);
  });
}
