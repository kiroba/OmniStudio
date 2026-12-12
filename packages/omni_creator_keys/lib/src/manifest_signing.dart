import 'attestation.dart';
import 'creator_key.dart';
import 'hex.dart';
import 'merkle.dart';

/// Manifest signing: how the compiler signs a manifest with the
/// creator's key, and stamps the public key of the key that actually
/// signed — never a key the manifest merely claims.
///
/// Manifest fields (spec v0, RULED):
/// - `schema_version` — the version field, NOT the crown packs'
///   `manifest_version`. Required; a manifest without it is refused.
/// - `author.handle` — the creator's handle, e.g. `kiro`, renders
///   `@kiro`. `@alex.creative` is placeholder text only, never a creator.
/// - `author.pubkey_ed25519` — stamped here, from the signing key.
/// - `integrity.file_hashes` / `integrity.merkle_root` /
///   `integrity.signature_ed25519` — the Merkle root and the Ed25519
///   signature over the root string (see [buildMerkleRoot]).
/// - `signing.status` — `ed25519` when signed, `unsigned` when compiled
///   without a key. An unsigned compile says so; it never fakes one.
/// - `attestation` — the platform attestation record (see
///   [AttestationRecord]), when one was issued for this key. A shipped
///   pack carries one; without it the verifier reports
///   `signedButUnattested`, never `verified`.
///
/// Supported `schema_version` values. Unknown versions are refused
/// (fail closed) by the verifier; the signer refuses to sign a
/// manifest whose version it does not know.
const Set<String> kSupportedSchemaVersions = <String>{'1.0.0'};

/// True when [manifest] claims a HUMAN_VERIFIED badge anywhere in
/// its tree: a `human_verified` key set to true, or a string value
/// of `HUMAN_VERIFIED` / `HUMAN_VERIFIED_CREATOR`.
///
/// Ruling 6 (Dec 11 2026): no HUMAN_VERIFIED on v0, no exceptions —
/// no real attestation before real signing (§12.4 rule 1). The
/// signer refuses to issue such a manifest and the verifier refuses
/// to honour one, so the badge can neither be minted nor claimed
/// until a real human-verification path exists.
bool manifestClaimsHumanVerified(Map<String, Object?> manifest) {
  bool scan(Object? value) {
    if (value is Map) {
      for (final MapEntry<Object?, Object?> e in value.entries) {
        if (e.key == 'human_verified' && e.value == true) return true;
        if (scan(e.value)) return true;
      }
      return false;
    }
    if (value is List) return value.any(scan);
    if (value is String) {
      return value == 'HUMAN_VERIFIED' ||
          value == 'HUMAN_VERIFIED_CREATOR';
    }
    return false;
  }

  return scan(manifest);
}

/// Signs [manifest] and returns a new manifest map (the input is not
/// mutated).
///
/// [fileHashes] is the pack's file-hash set, including `manifest.json`
/// as [kManifestPlaceholderHash]. [key] is the creator key that signs;
/// its public key is stamped into `author.pubkey_ed25519`. [attestation]
/// is the platform attestation for this key, when one exists.
///
/// Throws [ArgumentError] when the manifest has no `schema_version`,
/// an unsupported one, or no `author.handle`.
Future<Map<String, Object?>> signManifest({
  required Map<String, Object?> manifest,
  required Map<String, String> fileHashes,
  required CreatorKey key,
  AttestationRecord? attestation,
}) async {
  _checkManifest(manifest);
  final String merkleRoot = buildMerkleRoot(fileHashes);
  final List<int> signature = await key.signMerkleRoot(merkleRoot);

  final Map<String, Object?> out = _deepCopy(manifest);
  final Map<String, Object?> author =
      (out['author'] as Map<String, Object?>?) ?? <String, Object?>{};
  out['author'] = author;
  // The pack names the key that actually signed it.
  author['pubkey_ed25519'] = key.publicKeyHex;

  out['integrity'] = <String, Object?>{
    'file_hashes': Map<String, String>.from(fileHashes),
    'merkle_root': merkleRoot,
    'signature_ed25519': toHex(signature),
  };
  out['signing'] = const <String, Object?>{
    'status': 'ed25519',
    'note': 'Real Ed25519 signature (RFC 8032) over the Merkle root in '
        'integrity.signature_ed25519; verify against '
        'author.pubkey_ed25519.',
  };
  if (attestation != null) {
    out['attestation'] = attestation.toMap();
  }
  return out;
}

/// Builds the manifest for a compile without a key: file hashes and
/// Merkle root only, signature null, `signing.status` = `unsigned`.
/// Used exactly like the Python compiler's unsigned path — the pack is
/// honest about being unsigned, and the verifier reports it as such.
Map<String, Object?> unsignedManifest({
  required Map<String, Object?> manifest,
  required Map<String, String> fileHashes,
}) {
  _checkManifest(manifest);
  final String merkleRoot = buildMerkleRoot(fileHashes);
  final Map<String, Object?> out = _deepCopy(manifest);
  out['integrity'] = <String, Object?>{
    'file_hashes': Map<String, String>.from(fileHashes),
    'merkle_root': merkleRoot,
    'signature_ed25519': null,
  };
  out['signing'] = const <String, Object?>{
    'status': 'unsigned',
    'note': 'Compiled without a private key: file hashes and Merkle '
        'root only, no signature.',
  };
  return out;
}

void _checkManifest(Map<String, Object?> manifest) {
  final Object? version = manifest['schema_version'];
  if (version == null) {
    throw ArgumentError(
      'Manifest carries no schema_version; refusing to sign.',
    );
  }
  if (version is! String || !kSupportedSchemaVersions.contains(version)) {
    throw ArgumentError(
      'Unsupported schema_version: $version '
      '(supported: ${kSupportedSchemaVersions.join(', ')}).',
    );
  }
  final Object? author = manifest['author'];
  if (author is! Map || author['handle'] is! String) {
    throw ArgumentError(
      'Manifest carries no author.handle; refusing to sign.',
    );
  }
  if (manifestClaimsHumanVerified(manifest)) {
    throw ArgumentError(
      'Manifest claims HUMAN_VERIFIED; no such badge exists on v0 '
      '(ruling 6) — refusing to sign.',
    );
  }
}

Map<String, Object?> _deepCopy(Map<String, Object?> map) {
  final Map<String, Object?> out = <String, Object?>{};
  map.forEach((String key, Object? value) {
    if (value is Map<String, Object?>) {
      out[key] = _deepCopy(value);
    } else if (value is List) {
      out[key] = List<Object?>.from(value);
    } else {
      out[key] = value;
    }
  });
  return out;
}
