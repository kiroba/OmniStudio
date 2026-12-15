import 'dart:typed_data';

import 'package:omni_creator_keys/omni_creator_keys.dart';
import 'package:test/test.dart';

/// Kiro's Dec 11 2026 rulings, as code: 1 (session-only), 3
/// (revocation staleness/grace), 5 (caps + allow-list), 6 (no
/// HUMAN_VERIFIED on v0). Rulings 2 and 4 are ceremony/LPE work,
/// out of scope for this package.
void main() {
  const String platformSeedHex =
      '202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f';
  const String creatorSeedHex =
      '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';

  group('ruling 1: session-only keys', () {
    test('ephemeral store holds, signs, and wipes', () async {
      final EphemeralKeyStore store = EphemeralKeyStore();
      expect(store.hasKey, isFalse);
      final CreatorKey key = await store.createKey();
      expect(store.hasKey, isTrue);
      final Uint8List sig = await store.sign(<int>[1, 2, 3]);
      expect(sig.length, 64);
      store.wipe();
      expect(store.hasKey, isFalse);
      expect(key.isWiped, isTrue);
      expect(() => store.sign(<int>[1]), throwsStateError);
    });
  });

  group('ruling 5: caps and allow-list', () {
    test('caps are 10 MB per file, 50 MB total', () {
      expect(kDefaultMaxFileBytes, 10 * 1000 * 1000);
      expect(kDefaultMaxTotalBytes, 50 * 1000 * 1000);
    });

    test('file over the per-file cap is refused', () {
      final PackageValidationResult r = validatePackageEntries(
        <String>['assets/video/intro.mp4'],
        sizes: <String, int>{'assets/video/intro.mp4': 10 * 1000 * 1000 + 1},
      );
      expect(r.ok, isFalse);
      expect(r.rejections.single, contains('over size cap'));
    });

    test('pack over the total cap is refused', () {
      final PackageValidationResult r = validatePackageEntries(
        <String>['a.mp4', 'b.mp4', 'c.mp4', 'd.mp4', 'e.mp4', 'f.mp4'],
        sizes: <String, int>{
          for (final String p in <String>[
            'a.mp4', 'b.mp4', 'c.mp4', 'd.mp4', 'e.mp4', 'f.mp4',
          ])
            p: 9 * 1000 * 1000,
        },
      );
      expect(r.ok, isFalse);
      expect(r.rejections.single, contains('total size cap'));
    });

    test('ruled media categories pass; data files do not', () {
      final PackageValidationResult ok = validatePackageEntries(
        <String>[
          'manifest.json',
          'sprites/blunt.png',
          'sprites/anim.gif',
          'models/blunt.glb',
          'models/scene.gltf',
          'models/scene.bin',
          'audio/theme.ogg',
          'video/intro.mp4',
          'video/clip.webm',
          'video/clip.mov',
        ],
        sizes: const <String, int>{},
      );
      expect(ok.ok, isTrue, reason: ok.rejections.join(' '));

      for (final String bad in <String>[
        'data/item.json',
        'notes.txt',
        'readme.md',
        'run.exe',
        'hook/build.dart',
      ]) {
        final PackageValidationResult r =
            validatePackageEntries(<String>[bad]);
        expect(r.ok, isFalse, reason: '$bad must be refused');
      }
    });
  });

  group('ruling 6: no HUMAN_VERIFIED on v0', () {
    Map<String, Object?> manifestWith(Object? badge) => <String, Object?>{
          'schema_version': '1.0.0',
          'mod_id': 'omnimod.kiro.blunt',
          'version': '0.1.0',
          'title': 'The Blunt',
          'author': <String, Object?>{'handle': 'kiro'},
          if (badge != null) 'badge': badge,
        };

    test('signer refuses to issue a HUMAN_VERIFIED manifest', () async {
      final CreatorKey creator =
          await CreatorKey.fromSeed(fromHex(creatorSeedHex));
      expect(
        () => signManifest(
          manifest: manifestWith('HUMAN_VERIFIED_CREATOR'),
          fileHashes: const <String, String>{
            'manifest.json': kManifestPlaceholderHash,
          },
          key: creator,
        ),
        throwsArgumentError,
      );
    });

    test('verifier refuses a pack claiming HUMAN_VERIFIED', () async {
      final Uint8List bytes = buildPackageArchive(
        manifest: manifestWith('HUMAN_VERIFIED'),
        files: <String, List<int>>{
          'assets/sprites/blunt.png': 'PNGDATA'.codeUnits,
        },
      );
      final VerificationResult r = await verifyPackageBytes(bytes);
      expect(r.status, VerificationStatus.invalid);
      expect(r.reason, contains('HUMAN_VERIFIED'));
    });
  });

  group('ruling 3: published revocation list', () {
    Future<({Uint8List bytes, CreatorKey platform, String merkleRoot})>
        buildPack() async {
      final CreatorKey creator =
          await CreatorKey.fromSeed(fromHex(creatorSeedHex));
      final CreatorKey platform =
          await CreatorKey.fromSeed(fromHex(platformSeedHex));
      final Map<String, List<int>> files = <String, List<int>>{
        'assets/sprites/blunt.png': 'PNGDATA-blunt'.codeUnits,
      };
      final Map<String, String> hashes = <String, String>{
        'assets/sprites/blunt.png': sha256Hex(files.values.single),
        'manifest.json': kManifestPlaceholderHash,
      };
      final AttestationRecord attestation = await AttestationRecord.issue(
        handle: 'kiro',
        creatorKey: creator,
        platformKey: platform,
        issuedAt: '2026-12-12T10:00:00Z',
      );
      final Map<String, Object?> manifest = await signManifest(
        manifest: <String, Object?>{
          'schema_version': '1.0.0',
          'mod_id': 'omnimod.kiro.blunt',
          'version': '0.1.0',
          'title': 'The Blunt',
          'author': <String, Object?>{'handle': 'kiro'},
        },
        fileHashes: hashes,
        key: creator,
        attestation: attestation,
      );
      final Uint8List bytes =
          buildPackageArchive(manifest: manifest, files: files);
      final String root =
          (manifest['integrity']! as Map<String, Object?>)['merkle_root']!
              as String;
      return (bytes: bytes, platform: platform, merkleRoot: root);
    }

    test('defaults are 24h staleness, zero grace', () {
      expect(kRevocationMaxStalenessSeconds, 86400);
      expect(kRevocationGraceSeconds, 0);
    });

    test('list verifies under the platform key, fails closed without',
        () async {
      final CreatorKey platform =
          await CreatorKey.fromSeed(fromHex(platformSeedHex));
      final RevocationList list = await RevocationList.issue(
        set: RevokedSet(keyIds: <String>{'abc123'}),
        platformKey: platform,
        issuedAt: '2026-12-12T10:00:00Z',
      );
      expect(await list.verify(platform.publicKeyHex), isTrue);
      // No pinned platform key yet (ceremony pending): fail closed.
      expect(await list.verify(null), isFalse);
      // Tampered list does not verify.
      final RevocationList tampered = RevocationList(
        issuedAt: list.issuedAt,
        keyIds: const <String>[],
        merkleRoots: list.merkleRoots,
        signatureHex: list.signatureHex,
      );
      expect(await tampered.verify(platform.publicKeyHex), isFalse);
      // Roundtrip through the published map form.
      final RevocationList? parsed = RevocationList.fromMap(list.toMap());
      expect(parsed, isNotNull);
      expect(await parsed!.verify(platform.publicKeyHex), isTrue);
    });

    test('fresh inside 24h, stale past it, no grace', () async {
      final CreatorKey platform =
          await CreatorKey.fromSeed(fromHex(platformSeedHex));
      final RevocationList list = await RevocationList.issue(
        set: RevokedSet(),
        platformKey: platform,
        issuedAt: '2026-12-12T10:00:00Z',
      );
      expect(
        list.isFreshForNewVerification(DateTime.utc(2026, 12, 13, 9, 59)),
        isTrue,
      );
      expect(
        list.isFreshForNewVerification(DateTime.utc(2026, 12, 13, 10, 0, 1)),
        isFalse,
      );
    });

    test('fresh list naming the pack revokes it; stale list fails closed',
        () async {
      final (:bytes, :platform, :merkleRoot) = await buildPack();

      final RevocationList fresh = await RevocationList.issue(
        set: RevokedSet(merkleRoots: <String>{merkleRoot}),
        platformKey: platform,
        issuedAt: '2026-12-12T10:00:00Z',
      );
      final VerificationResult revokedResult = await verifyPackageBytes(
        bytes,
        platformPublicKeyHex: platform.publicKeyHex,
        revocationList: fresh,
        now: DateTime.utc(2026, 12, 12, 12),
      );
      expect(revokedResult.status, VerificationStatus.revoked);

      final RevocationList stale = await RevocationList.issue(
        set: RevokedSet(),
        platformKey: platform,
        issuedAt: '2026-12-10T10:00:00Z',
      );
      final VerificationResult staleResult = await verifyPackageBytes(
        bytes,
        platformPublicKeyHex: platform.publicKeyHex,
        revocationList: stale,
        now: DateTime.utc(2026, 12, 12, 12),
      );
      expect(staleResult.status, VerificationStatus.invalid);
      expect(staleResult.reason, contains('stale'));

      // Fresh, empty list: the pack verifies.
      final RevocationList empty = await RevocationList.issue(
        set: RevokedSet(),
        platformKey: platform,
        issuedAt: '2026-12-12T10:00:00Z',
      );
      final VerificationResult okResult = await verifyPackageBytes(
        bytes,
        platformPublicKeyHex: platform.publicKeyHex,
        revocationList: empty,
        now: DateTime.utc(2026, 12, 12, 12),
      );
      expect(okResult.status, VerificationStatus.verified);
    });
  });
}
