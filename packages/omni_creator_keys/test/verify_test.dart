import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:omni_creator_keys/omni_creator_keys.dart';
import 'package:test/test.dart';

/// End-to-end: sign a pack, verify it, then break it every way the
/// verifier must catch.
void main() {
  const String platformSeedHex =
      '202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f';
  const String creatorSeedHex =
      '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';

  Map<String, Object?> baseManifest() => <String, Object?>{
        'schema_version': '1.0.0',
        'mod_id': 'omnimod.kiro.blunt',
        'version': '0.1.0',
        'title': 'The Blunt',
        'author': <String, Object?>{'handle': 'kiro'},
      };

  Map<String, List<int>> packFiles() => <String, List<int>>{
        'assets/sprites/blunt.png': 'PNGDATA-blunt'.codeUnits,
        'assets/audio/blunt.ogg': 'OGGDATA-blunt'.codeUnits,
      };

  Map<String, String> fileHashes(Map<String, List<int>> files) {
    final Map<String, String> hashes = <String, String>{
      for (final MapEntry<String, List<int>> e in files.entries)
        e.key: sha256Hex(e.value),
    };
    hashes['manifest.json'] = kManifestPlaceholderHash;
    return hashes;
  }

  Future<({Uint8List bytes, CreatorKey creator, CreatorKey platform})>
      buildSignedPack() async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    final CreatorKey platform =
        await CreatorKey.fromSeed(fromHex(platformSeedHex));
    final AttestationRecord attestation = await AttestationRecord.issue(
      handle: 'kiro',
      creatorKey: creator,
      platformKey: platform,
      issuedAt: '2026-12-05T10:30:00-06:00',
    );
    final Map<String, Object?> manifest = await signManifest(
      manifest: baseManifest(),
      fileHashes: fileHashes(packFiles()),
      key: creator,
      attestation: attestation,
    );
    final Uint8List bytes = buildPackageArchive(
      manifest: manifest,
      files: packFiles(),
    );
    return (bytes: bytes, creator: creator, platform: platform);
  }

  test('signManifest stamps the signing key and the pack verifies', () async {
    final (:bytes, :creator, :platform) = await buildSignedPack();
    final VerificationResult result = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: platform.publicKeyHex,
    );
    expect(result.status, VerificationStatus.verified);
    expect(result.isVerified, isTrue);
    expect(result.handle, 'kiro');
    expect(result.keyId, creator.keyId);
    creator.wipe();
    platform.wipe();
  });

  test('unsigned pack verifies as unsigned, never verified', () async {
    final Map<String, Object?> manifest = unsignedManifest(
      manifest: baseManifest(),
      fileHashes: fileHashes(packFiles()),
    );
    expect(manifest['signing'],
        <String, Object?>{'status': 'unsigned', 'note': isNotNull});
    final Uint8List bytes = buildPackageArchive(
      manifest: manifest,
      files: packFiles(),
    );
    final VerificationResult result =
        await verifyPackageBytes(bytes);
    expect(result.status, VerificationStatus.unsigned);
    expect(result.isVerified, isFalse);
  });

  test('no attestation means signedButUnattested, never verified', () async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    final Map<String, Object?> manifest = await signManifest(
      manifest: baseManifest(),
      fileHashes: fileHashes(packFiles()),
      key: creator,
    );
    final Uint8List bytes = buildPackageArchive(
      manifest: manifest,
      files: packFiles(),
    );
    final VerificationResult result = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex:
          '0x29acbae141bccaf0b22e1a94d34d0bc7361e526d0bfe12c89794bc9322966dd7',
    );
    expect(result.status, VerificationStatus.signedButUnattested);
    expect(result.isVerified, isFalse);
    creator.wipe();
  });

  test('no pinned platform key fails attestation closed', () async {
    final (:bytes, :creator, :platform) = await buildSignedPack();
    final VerificationResult result = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: null,
    );
    expect(result.status, VerificationStatus.invalid);
    expect(result.reason, contains('No platform public key is pinned'));
    creator.wipe();
    platform.wipe();
  });

  test('tampered file fails on hash mismatch', () async {
    final (:bytes, :creator, :platform) = await buildSignedPack();
    // Rebuild the archive with one file's bytes changed, same manifest.
    final List<PackageEntry> entries = readPackageArchive(bytes);
    final Map<String, Object?>? manifest = readManifest(entries);
    final Map<String, List<int>> files = <String, List<int>>{
      for (final PackageEntry e in entries)
        if (e.name != 'manifest.json') e.name: e.bytes.toList(),
    };
    files['assets/sprites/blunt.png'] = 'TAMPERED'.codeUnits;
    final Uint8List tampered = buildPackageArchive(
      manifest: manifest!,
      files: files,
    );
    final VerificationResult result = await verifyPackageBytes(
      tampered,
      platformPublicKeyHex: platform.publicKeyHex,
    );
    expect(result.status, VerificationStatus.invalid);
    expect(result.reason, contains('File hash mismatch'));
    creator.wipe();
    platform.wipe();
  });

  test('wrong platform key fails attestation', () async {
    final (:bytes, :creator, :platform) = await buildSignedPack();
    final CreatorKey otherPlatform = await CreatorKey.generate();
    final VerificationResult result = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: otherPlatform.publicKeyHex,
    );
    expect(result.status, VerificationStatus.invalid);
    expect(result.reason, contains('attestation does NOT verify'));
    creator.wipe();
    platform.wipe();
    otherPlatform.wipe();
  });

  test('revoked key and revoked pack are both refused', () async {
    final (:bytes, :creator, :platform) = await buildSignedPack();
    final VerificationResult before = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: platform.publicKeyHex,
    );
    expect(before.isVerified, isTrue);

    // Key revocation.
    final RevokedSet revoked = RevokedSet();
    final RevocationEvent keyEvent = await RevocationEvent.revokeKey(
      creatorKey: creator,
      reason: 'key-compromised',
      revokedAt: '2026-12-05T11:00:00-06:00',
    );
    expect(await revoked.apply(keyEvent), isTrue);
    final VerificationResult afterKeyRevoke = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: platform.publicKeyHex,
      revoked: revoked,
    );
    expect(afterKeyRevoke.status, VerificationStatus.revoked);

    // Pack revocation (fresh set, key live).
    final RevokedSet packRevoked = RevokedSet();
    final RevocationEvent packEvent =
        await RevocationEvent.revokePackage(
      creatorKey: creator,
      merkleRoot: before.merkleRoot!,
      reason: 'pack-withdrawn',
      revokedAt: '2026-12-05T11:05:00-06:00',
    );
    expect(await packRevoked.apply(packEvent), isTrue);
    final VerificationResult afterPackRevoke = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: platform.publicKeyHex,
      revoked: packRevoked,
    );
    expect(afterPackRevoke.status, VerificationStatus.revoked);

    // An unverified revocation never lands in the set.
    final RevokedSet attacked = RevokedSet();
    final Map<String, Object?> forged = keyEvent.toMap();
    forged['reason'] = 'other';
    final RevocationEvent? forgedEvent =
        RevocationEvent.fromMap(forged);
    expect(forgedEvent, isNotNull);
    expect(await attacked.apply(forgedEvent!), isFalse);
    expect(attacked.isRevokedKey(creator.keyId), isFalse);

    // RevokedSet JSON round-trips.
    final RevokedSet restored =
        RevokedSet.fromJson(revoked.toJson());
    expect(restored.isRevokedKey(creator.keyId), isTrue);

    creator.wipe();
    platform.wipe();
  });

  test('data-only: an executable in the pack fails verification', () async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    final CreatorKey platform =
        await CreatorKey.fromSeed(fromHex(platformSeedHex));
    final Map<String, List<int>> files = <String, List<int>>{
      'assets/sprites/blunt.png': 'PNGDATA'.codeUnits,
      'run.exe': 'MZ...'.codeUnits,
    };
    final AttestationRecord attestation = await AttestationRecord.issue(
      handle: 'kiro',
      creatorKey: creator,
      platformKey: platform,
      issuedAt: '2026-12-05T10:30:00-06:00',
    );
    final Map<String, Object?> manifest = await signManifest(
      manifest: baseManifest(),
      fileHashes: fileHashes(files),
      key: creator,
      attestation: attestation,
    );
    final Uint8List bytes = buildPackageArchive(
      manifest: manifest,
      files: files,
    );
    final VerificationResult result = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: platform.publicKeyHex,
    );
    expect(result.status, VerificationStatus.invalid);
    expect(result.reason, contains('Data-only check failed'));
    creator.wipe();
    platform.wipe();
  });

  test('unknown schema_version is refused', () async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    final Map<String, Object?> manifest = baseManifest()
      ..['schema_version'] = '9.9.9';
    expect(
      () => signManifest(
        manifest: manifest,
        fileHashes: fileHashes(packFiles()),
        key: creator,
      ),
      throwsArgumentError,
    );
    creator.wipe();
  });

  test('signing refuses a manifest with no author handle', () async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    final Map<String, Object?> manifest = baseManifest()
      ..remove('author');
    expect(
      () => signManifest(
        manifest: manifest,
        fileHashes: fileHashes(packFiles()),
        key: creator,
      ),
      throwsArgumentError,
    );
    creator.wipe();
  });

  test('attestation rejects a bad handle', () async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    final CreatorKey platform =
        await CreatorKey.fromSeed(fromHex(platformSeedHex));
    expect(
      () => AttestationRecord.issue(
        handle: 'Kiro With Spaces!',
        creatorKey: creator,
        platformKey: platform,
        issuedAt: '2026-12-05T10:30:00-06:00',
      ),
      throwsArgumentError,
    );
    creator.wipe();
    platform.wipe();
  });

  test('attestation refuses self-attestation: creator and platform keys must differ', () async {
    final CreatorKey creator =
        await CreatorKey.fromSeed(fromHex(creatorSeedHex));
    // Issuance refuses when the platform key IS the creator key.
    expect(
      () => AttestationRecord.issue(
        handle: 'kiro',
        creatorKey: creator,
        platformKey: creator,
        issuedAt: '2026-12-05T10:30:00-06:00',
      ),
      throwsArgumentError,
    );
    // And a pack carrying a self-attestation never verifies, even
    // though the signature itself checks out: build the record by
    // hand (issue() refuses it) with the creator key signing its own
    // handle -> pubkey binding.
    final Map<String, Object?> unsigned = <String, Object?>{
      'creator_pubkey_ed25519': creator.publicKeyHex,
      'handle': 'kiro',
      'issued_at': '2026-12-05T10:30:00-06:00',
      'key_id': creator.keyId,
      'type': 'creator-attestation',
      'version': 1,
    };
    final List<int> sig =
        await creator.sign(utf8.encode(canonicalJson(unsigned)));
    final AttestationRecord selfAttested = AttestationRecord(
      handle: 'kiro',
      creatorPubkeyHex: creator.publicKeyHex,
      keyId: creator.keyId,
      issuedAt: '2026-12-05T10:30:00-06:00',
      signatureHex: toHex(sig),
    );
    final Map<String, Object?> manifest = await signManifest(
      manifest: baseManifest(),
      fileHashes: fileHashes(packFiles()),
      key: creator,
      attestation: selfAttested,
    );
    final Uint8List bytes = buildPackageArchive(
      manifest: manifest,
      files: packFiles(),
    );
    final VerificationResult result = await verifyPackageBytes(
      bytes,
      platformPublicKeyHex: creator.publicKeyHex,
    );
    expect(result.status, VerificationStatus.invalid);
    expect(result.reason, contains('self-attestation'));
    creator.wipe();
  });
}
