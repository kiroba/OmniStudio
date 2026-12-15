/// Data-only package validation (§12, RULED).
///
/// Packages are data-only — no build hooks, scripts, or executables,
/// ever. The compiler enforces this with an allow-list, not a deny-list:
/// anything not on the list is rejected, so a new dangerous type is
/// refused by default instead of admitted by oversight.
///
/// This is the check the Python reference compiler does NOT have (it
/// packs whatever is in the source directory). Slice 1 wires this into
/// the compile step before any hashing or signing; preview calls the
/// same check before loading any asset (validate first, load second,
/// fail closed).
library;

/// File extensions a pack may contain (lowercase, without the dot).
/// The allow-list is the ruled media-asset categories (spec §3,
/// §12.4 rule 3; ruling 5, Dec 11 2026): image, 3D model, audio,
/// video, GIF. Data files (json/txt/md) are not media assets and are
/// refused; the manifest itself is exempt (see [kManifestFileName]).
/// `bin` stays as the glTF external buffer — part of the 3D model,
/// not a standalone data file.
const Set<String> kDefaultAllowedExtensions = <String>{
  // Image (GIF is its own ruled category; same extension).
  'png', 'jpg', 'jpeg', 'webp', 'gif',
  // 3D model.
  'glb', 'gltf', 'bin',
  // Audio.
  'ogg', 'mp3', 'wav',
  // Video.
  'mp4', 'webm', 'mov',
};

/// Default per-file cap: 10 MB (ruling 5, Dec 11 2026, v0).
const int kDefaultMaxFileBytes = 10 * 1000 * 1000;

/// Default whole-pack cap: 50 MB (ruling 5, Dec 11 2026, v0).
const int kDefaultMaxTotalBytes = 50 * 1000 * 1000;

/// The manifest itself: always allowed, whatever the allow-list says.
const String kManifestFileName = 'manifest.json';

/// The result of [validatePackageEntries]: [ok] plus every reason the
/// pack was refused. Empty [rejections] means the pack may proceed.
class PackageValidationResult {
  const PackageValidationResult({required this.ok, required this.rejections});

  final bool ok;
  final List<String> rejections;
}

/// Validates a pack's entry list before hashing, signing, or loading.
///
/// [paths] are relative posix paths as they will appear in the archive.
/// [sizes] maps the same paths to byte sizes when known (missing entries
/// skip the size checks, never pass them silently — the caller must
/// supply sizes for a real compile).
///
/// Refused, each with its reason:
/// - empty, absolute, or traversing (`..`, backslash, leading `/`) paths;
/// - duplicate paths;
/// - extensions not on [allowedExtensions] (case-insensitive), except
///   [kManifestFileName];
/// - a file over [maxFileBytes], or a total over [maxTotalBytes].
PackageValidationResult validatePackageEntries(
  Iterable<String> paths, {
  Map<String, int>? sizes,
  Set<String>? allowedExtensions,
  int maxFileBytes = kDefaultMaxFileBytes,
  int maxTotalBytes = kDefaultMaxTotalBytes,
}) {
  final Set<String> allowed =
      (allowedExtensions ?? kDefaultAllowedExtensions)
          .map((e) => e.toLowerCase())
          .toSet();
  final List<String> rejections = <String>[];
  final Set<String> seen = <String>{};
  int total = 0;

  for (final String path in paths) {
    if (path.isEmpty) {
      rejections.add('Empty entry path.');
      continue;
    }
    if (path.startsWith('/') ||
        path.contains('\\') ||
        path.split('/').contains('..')) {
      rejections.add('Unsafe entry path: $path.');
      continue;
    }
    if (!seen.add(path)) {
      rejections.add('Duplicate entry path: $path.');
      continue;
    }
    if (path != kManifestFileName) {
      final int dot = path.lastIndexOf('.');
      final String ext = dot < 0
          ? ''
          : path.substring(dot + 1).toLowerCase();
      if (!allowed.contains(ext)) {
        rejections.add(
          'Disallowed file type: $path (extension .$ext is not on the '
          'allow-list; packages are data-only).',
        );
      }
    }
    final int? size = sizes?[path];
    if (size != null) {
      total += size;
      if (size > maxFileBytes) {
        rejections.add(
          'File over size cap: $path ($size bytes, cap $maxFileBytes).',
        );
      }
    }
  }
  if (total > maxTotalBytes) {
    rejections.add(
      'Pack over total size cap: $total bytes, cap $maxTotalBytes.',
    );
  }
  return PackageValidationResult(
    ok: rejections.isEmpty,
    rejections: rejections,
  );
}
