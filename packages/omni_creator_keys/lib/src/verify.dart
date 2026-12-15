import 'dart:typed_data';

import 'attestation.dart';
import 'creator_key.dart';
import 'hex.dart';
import 'manifest_signing.dart';
import 'merkle.dart';
import 'package_io.dart';
import 'package_validation.dart';
import 'revocation.dart';
import 'revocation_list.dart';

/// Verification: how a verifier checks a pack's signature against the
/// stamped pubkey, and how revocation is honoured.
///
/// Order of checks (fail closed at the first failure; the [reason]
/// names it):
/// 1. The bytes are a readable zip with a parsing `manifest.json`.
/// 2. `schema_version` is present and supported, and the manifest
///    claims no HUMAN_VERIFIED badge (ruling 6: none exists on v0).
/// 3. Every entry passes the data-only allow-list ([validatePackageEntries]).
/// 4. Every file's SHA-256 matches the manifest's `integrity.file_hashes`.
/// 5. The Merkle root rebuilds from those hashes.
/// 6. A signature is present; it verifies under `author.pubkey_ed25519`.
/// 7. An attestation is present and verifies under the pinned platform
///    key, binding the same handle and pubkey as the manifest.
/// 8. Neither the key nor the pack's Merkle root is revoked — by the
///    caller's [RevokedSet] or by a published signed [RevocationList].
///    A list backing a NEW verification must verify under the pinned
///    platform key and be fresh (ruling 3: max staleness 24h, grace
///    0); stale or unverifiable fails closed. Callers re-checking an
///    already-installed pack pass no list — staleness alone never
///    bricks an existing install — but still pass the revoked set,
///    so a revoked hash is refused at load everywhere (§12.5).
///
/// Step 7 is what separates `verified` from `signedButUnattested`: a
/// pack can be correctly signed and still not be a platform-attested
/// creator pack. Preview and loaders must treat anything but
/// [VerificationStatus.verified] as "do not trust", and must run this
/// check before loading any asset (validate first, load second).

/// The verdict on a pack.
enum VerificationStatus {
  /// Every check passed: hashes, Merkle root, creator signature,
  /// platform attestation, not revoked.
  verified,

  /// Signature checks out, but the pack carries no platform
  /// attestation. Correctly signed, not platform-vouched. Never
  /// treated as verified.
  signedButUnattested,

  /// Hashes and Merkle root check out, but the pack carries no
  /// signature at all.
  unsigned,

  /// The key or this pack was revoked. Refused, permanently.
  revoked,

  /// Any other failure: unreadable, bad manifest, hash mismatch,
  /// bad signature, bad attestation, disallowed file type.
  invalid,
}

/// The result of [verifyPackageBytes]: a status plus the human-readable
/// reason, and the identifiers the caller needs for display.
class VerificationResult {
  const VerificationResult({
    required this.status,
    required this.reason,
    this.merkleRoot,
    this.keyId,
    this.handle,
  });

  final VerificationStatus status;
  final String reason;
  final String? merkleRoot;
  final String? keyId;
  final String? handle;

  /// True only for [VerificationStatus.verified].
  bool get isVerified => status == VerificationStatus.verified;

  @override
  String toString() => 'VerificationResult($status: $reason)';
}

/// Verifies a pack end to end. [platformPublicKeyHex] is the pinned
/// platform public key; null (none pinned yet) fails attestation
/// closed. [revoked] is the revoked set to honour; null means an
/// empty set. [revocationList], when given, is the published signed
/// list backing this NEW verification: it must verify under
/// [platformPublicKeyHex] and be fresh at [now] (default: the
/// current time) or verification fails closed (ruling 3). Never
/// throws: every failure is a result, not an exception.
Future<VerificationResult> verifyPackageBytes(
  Uint8List bytes, {
  String? platformPublicKeyHex,
  RevokedSet? revoked,
  RevocationList? revocationList,
  DateTime? now,
}) async {
  VerificationResult invalid(String reason, {String? merkleRoot}) =>
      VerificationResult(
        status: VerificationStatus.invalid,
        reason: reason,
        merkleRoot: merkleRoot,
      );

  // 1. Readable zip with a parsing manifest.
  final List<PackageEntry> entries;
  try {
    entries = readPackageArchive(bytes);
  } on FormatException catch (e) {
    return invalid('Cannot open archive: ${e.message}');
  }
  final Map<String, Object?>? manifest;
  try {
    manifest = readManifest(entries);
  } on FormatException catch (e) {
    return invalid(e.message);
  }
  if (manifest == null) {
    return invalid('Archive carries no manifest.json.');
  }

  // 2. schema_version present and supported; no HUMAN_VERIFIED
  // claim (ruling 6 — the badge does not exist on v0, so a pack
  // claiming it is refused, whoever signed it).
  final Object? version = manifest['schema_version'];
  if (version is! String || !kSupportedSchemaVersions.contains(version)) {
    return invalid('Unsupported or missing schema_version: $version.');
  }
  if (manifestClaimsHumanVerified(manifest)) {
    return invalid(
      'Manifest claims HUMAN_VERIFIED; no such badge exists on v0 '
      '(ruling 6).',
    );
  }

  // 3. Data-only allow-list, before any asset is touched.
  final Map<String, int> sizes = <String, int>{
    for (final PackageEntry e in entries) e.name: e.bytes.length,
  };
  final PackageValidationResult dataCheck = validatePackageEntries(
    entries.map((e) => e.name),
    sizes: sizes,
  );
  if (!dataCheck.ok) {
    return invalid(
      'Data-only check failed: ${dataCheck.rejections.join(' ')}',
    );
  }

  // 4. Every file hash matches the manifest.
  final Object? integrity = manifest['integrity'];
  if (integrity is! Map<String, Object?>) {
    return invalid('Manifest carries no integrity block.');
  }
  final Object? recorded = integrity['file_hashes'];
  if (recorded is! Map) {
    return invalid('Integrity block carries no file hashes.');
  }
  final Map<String, String> recomputed = <String, String>{};
  for (final PackageEntry entry in entries) {
    if (entry.name == kManifestFileName) continue;
    recomputed[entry.name] = sha256Hex(entry.bytes);
  }
  recomputed[kManifestFileName] = kManifestPlaceholderHash;
  for (final MapEntry<String, String> e in recomputed.entries) {
    if (recorded[e.key] != e.value) {
      return invalid('File hash mismatch: ${e.key}.');
    }
  }
  for (final String path in recorded.keys) {
    if (!recomputed.containsKey(path)) {
      return invalid('File hash mismatch: $path.');
    }
  }

  // 5. Merkle root rebuilds.
  final String merkleRoot = buildMerkleRoot(recomputed);
  if (merkleRoot != integrity['merkle_root']) {
    return invalid('Merkle root mismatch.');
  }

  // 6. Signature present and valid under the stamped pubkey.
  final Object? author = manifest['author'];
  final String? pubkey = author is Map
      ? author['pubkey_ed25519'] as String?
      : null;
  final String? handle = author is Map
      ? author['handle'] as String?
      : null;
  final String? signatureHex = integrity['signature_ed25519'] as String?;
  if (signatureHex == null) {
    return VerificationResult(
      status: VerificationStatus.unsigned,
      reason: 'File hashes and Merkle root verify, but the pack is unsigned.',
      merkleRoot: merkleRoot,
      handle: handle,
    );
  }
  if (pubkey == null || !isHex(pubkey, 32)) {
    return invalid(
      'Pack is signed but no valid public key is stamped.',
      merkleRoot: merkleRoot,
    );
  }
  List<int> signature;
  try {
    signature = fromHex(signatureHex);
  } catch (_) {
    return invalid(
      'Signature is not valid hex.',
      merkleRoot: merkleRoot,
    );
  }
  final bool sigOk = await CreatorKey.verifyMerkleRoot(
    merkleRootHex: merkleRoot,
    signature: signature,
    publicKeyHex: pubkey,
  );
  if (!sigOk) {
    return invalid(
      'Ed25519 signature does NOT verify.',
      merkleRoot: merkleRoot,
    );
  }
  String keyId;
  try {
    keyId = _keyIdFor(pubkey);
  } catch (_) {
    return invalid('Stamped public key is malformed.', merkleRoot: merkleRoot);
  }

  // 7. Attestation present and valid under the pinned platform key.
  final Object? attestationMap = manifest['attestation'];
  if (attestationMap == null) {
    return VerificationResult(
      status: VerificationStatus.signedButUnattested,
      reason: 'Signature verifies, but the pack carries no platform '
          'attestation.',
      merkleRoot: merkleRoot,
      keyId: keyId,
      handle: handle,
    );
  }
  if (attestationMap is! Map<String, Object?>) {
    return invalid(
      'Attestation block is malformed.',
      merkleRoot: merkleRoot,
    );
  }
  final AttestationRecord? attestation =
      AttestationRecord.fromMap(attestationMap);
  if (attestation == null) {
    return invalid(
      'Attestation block is malformed.',
      merkleRoot: merkleRoot,
    );
  }
  if (platformPublicKeyHex == null) {
    return invalid(
      'No platform public key is pinned, so the attestation cannot be '
      'verified.',
      merkleRoot: merkleRoot,
    );
  }
  if (!await attestation.verify(platformPublicKeyHex)) {
    return invalid(
      'Platform attestation does NOT verify.',
      merkleRoot: merkleRoot,
    );
  }
  // Self-attestation is refused: the creator key and the platform key
  // must be two different keys. A pack whose attestation binds a
  // creator key that IS the pinned platform key is the creator
  // vouching for itself, not platform attestation.
  if (attestation.creatorPubkeyHex.toLowerCase() ==
      platformPublicKeyHex.toLowerCase()) {
    return invalid(
      'Attestation is self-attestation: the creator key is the '
      'platform key.',
      merkleRoot: merkleRoot,
    );
  }
  if (attestation.creatorPubkeyHex.toLowerCase() != pubkey.toLowerCase() ||
      attestation.handle != handle) {
    return invalid(
      'Attestation binds a different handle or public key than the '
      'manifest.',
      merkleRoot: merkleRoot,
    );
  }

  // 8. Revocation. A published list backing this new verification
  // must verify and be fresh, or verification fails closed
  // (ruling 3: max staleness 24h, grace 0).
  final RevokedSet revokedSet = revoked ?? RevokedSet();
  if (revocationList != null) {
    if (!await revocationList.verify(platformPublicKeyHex)) {
      return invalid(
        'Published revocation list does NOT verify under the pinned '
        'platform key.',
        merkleRoot: merkleRoot,
      );
    }
    if (!revocationList.isFreshForNewVerification(now ?? DateTime.now())) {
      return invalid(
        'Published revocation list is stale (issued '
        '${revocationList.issuedAt}); new verification fails closed '
        'until a fresh list is fetched.',
        merkleRoot: merkleRoot,
      );
    }
    final RevokedSet listed = revocationList.revokedSet;
    if (listed.isRevokedKey(keyId) ||
        listed.isRevokedPackage(merkleRoot)) {
      return VerificationResult(
        status: VerificationStatus.revoked,
        reason: 'Refused: the creator key or this pack is on the '
            'published revocation list.',
        merkleRoot: merkleRoot,
        keyId: keyId,
        handle: handle,
      );
    }
  }
  if (revokedSet.isRevokedKey(keyId) ||
      revokedSet.isRevokedPackage(merkleRoot)) {
    return VerificationResult(
      status: VerificationStatus.revoked,
      reason: 'Refused: the creator key or this pack was revoked.',
      merkleRoot: merkleRoot,
      keyId: keyId,
      handle: handle,
    );
  }

  return VerificationResult(
    status: VerificationStatus.verified,
    reason: 'Verified: file hashes, Merkle root $merkleRoot, Ed25519 '
        'signature under key $keyId, platform attestation for @$handle.',
    merkleRoot: merkleRoot,
    keyId: keyId,
    handle: handle,
  );
}

String _keyIdFor(String pubkeyHex) {
  final List<int> pub = fromHex(pubkeyHex);
  if (pub.length != 32) throw const FormatException('Bad pubkey length.');
  return sha256Hex(pub).substring(0, 16);
}
