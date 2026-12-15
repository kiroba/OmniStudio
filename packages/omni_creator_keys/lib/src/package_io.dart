import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package_validation.dart';

/// Minimal zip read/write for `.omnimod` packs (a zip with a
/// `manifest.json` at the root).
///
/// The archive is the transport, not the trust: [readPackageArchive]
/// returns the raw entries and lets the verifier decide. It never
/// executes, extracts to disk, or follows anything inside the pack.

/// One entry of a pack archive.
class PackageEntry {
  const PackageEntry({required this.name, required this.bytes});

  /// Archive path (posix, as stored).
  final String name;

  /// Raw bytes.
  final Uint8List bytes;
}

/// Builds a pack archive from a manifest map and file bytes. The
/// manifest is written as `manifest.json` (2-space indented JSON).
/// Used by the compiler and by tests.
Uint8List buildPackageArchive({
  required Map<String, Object?> manifest,
  required Map<String, List<int>> files,
}) {
  final Archive archive = Archive();
  final List<int> manifestBytes = utf8.encode(jsonEncode(manifest));
  archive.addFile(ArchiveFile(
    kManifestFileName,
    manifestBytes.length,
    manifestBytes,
  ));
  final List<String> names = files.keys.toList()..sort();
  for (final String name in names) {
    final List<int> bytes = files[name]!;
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }
  final List<int> encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}

/// Reads a pack archive. Returns the entries in archive order.
/// Throws [FormatException] when [bytes] are not a zip.
List<PackageEntry> readPackageArchive(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (e) {
    throw FormatException('Not a readable zip archive: $e');
  }
  final List<PackageEntry> out = <PackageEntry>[];
  for (final ArchiveFile file in archive.files) {
    if (file.isFile) {
      out.add(PackageEntry(
        name: file.name,
        bytes: Uint8List.fromList(file.content as List<int>),
      ));
    }
  }
  return out;
}

/// Parses the manifest out of [entries]. Returns null when there is no
/// `manifest.json`, and throws [FormatException] when it does not parse
/// or is not a JSON object.
Map<String, Object?>? readManifest(List<PackageEntry> entries) {
  for (final PackageEntry entry in entries) {
    if (entry.name == kManifestFileName) {
      final Object? decoded;
      try {
        decoded = jsonDecode(String.fromCharCodes(entry.bytes));
      } catch (e) {
        throw FormatException('manifest.json does not parse: $e');
      }
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('manifest.json is not a JSON object.');
      }
      return decoded;
    }
  }
  return null;
}
