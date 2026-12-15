import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;

/// File hashing and Merkle root, byte-identical to the Python reference
/// compiler (kiroba/The-Omniverse, core/engines/omni_mod_compiler.py):
///
/// - one SHA-256 hex digest per file (lowercase, no `0x` prefix);
/// - the Merkle root is SHA-256 over the sorted `path:hash` pairs joined
///   with no separator, as UTF-8, returned as `0x` + hex;
/// - `manifest.json` enters the hash set as 64 zeroes, because the
///   manifest is finalised *after* the root is computed (it carries the
///   root and the signature). Packs compiled before signing keep the
///   same roots; only the signature changes.
///
/// A Dart-signed pack therefore verifies under the Python
/// `verify_mod_package`, and vice versa. The cross-language test
/// (test/cross_language_test.dart) locks this with vectors computed
/// from the Python implementation.

/// SHA-256 hex digest (lowercase, no `0x` prefix) of [bytes].
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// The placeholder hash the manifest carries in the file-hash set
/// before it is finalised: 64 zeroes.
const String kManifestPlaceholderHash =
    '0000000000000000000000000000000000000000000000000000000000000000';

/// Builds the Merkle root over [fileHashes] (relative posix path ->
/// SHA-256 hex digest). Paths are sorted; the digest is
/// `0x` + hex of SHA-256 over the joined `path:hash` strings.
String buildMerkleRoot(Map<String, String> fileHashes) {
  final List<MapEntry<String, String>> sorted = fileHashes.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  final String combined =
      sorted.map((e) => '${e.key}:${e.value}').join();
  return '0x${sha256.convert(utf8.encode(combined)).toString()}';
}
