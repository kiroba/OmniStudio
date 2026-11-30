# Engine — vendored 3D module

The 3D module of the OmniStudio engine, absorbed (vendored) per the
Nov 27 engine spec §2 (Absorb) and §4 (Home: the OmniStudio repo).
It is the engine — not an outside package — so it lives in this tree
and is versioned with it.

## flutter_scene 0.24.5

- Upstream: https://github.com/bdero/flutter_scene
- Vendored from tag `flutter_scene-0.24.5`,
  commit `b7a2eeba0e1113473a25ddcad49d671659357a85`
- Vendored: Nov 29, 2026 (9x9 engine slice 3)
- License: MIT — see `flutter_scene/LICENSE` and
  `flutter_scene/THIRD_PARTY_NOTICES.md`
- `scene` (the `.fscene` document core) comes from the same tag;
  its version on the tag is 0.4.2. License: MIT — see
  `scene/LICENSE`.

## Adaptations (the only changes from upstream)

- `resolution: workspace` removed from both vendored pubspecs, so the
  packages resolve as ordinary path/git dependencies instead of
  members of the upstream pub workspace.
- `flutter_scene`'s `scene` dependency changed from hosted
  (`scene: ^0.4.2`) to `path: ../scene`, so the vendored pair
  resolves inside the tree together — a consumer of the vendored
  `flutter_scene` never silently pulls the hosted `scene` from pub.

Nothing else is modified. Upstream fixes do not flow in
automatically; re-vendor deliberately and record the new version
here.

## What is NOT vendored

Only `packages/flutter_scene` and `packages/scene` are in this tree.
The physics, audio, editor, backend, and codegen packages from the
upstream repo are not needed by any current slice and were left out.

Binary files the GitHub connector cannot push (test fixtures under
`flutter_scene/test/fixtures/`, `flutter_scene/screenshots/`) are
also left out — the package's own test suite is not run from this
tree, so nothing in the tree consumes them. The five runtime assets
under `flutter_scene/assets/` (dfg.bin, ltc.bin, royal_esplanade.png,
smaa_area.bin, smaa_search.bin) ARE vendored, uploaded separately,
because the package declares them and a consumer build needs them
present.

## Consumers

Reference it via git + path, e.g. in a pubspec:

```yaml
flutter_scene:
  git:
    url: https://github.com/kiroba/OmniStudio.git
    path: engine/flutter_scene
```

The consuming app needs `hook/build.dart` calling `buildScenes` /
`buildMaterials` (from `package:flutter_scene/build_hooks.dart`),
even with zero scene assets — the hook compiles the engine's own
shader bundles. Flutter GPU must be enabled in the app (Android:
`io.flutter.embedding.android.EnableFlutterGPU` meta-data) or
nothing renders.
