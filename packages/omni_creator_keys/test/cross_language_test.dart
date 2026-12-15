import 'dart:typed_data';

import 'package:omni_creator_keys/omni_creator_keys.dart';
import 'package:test/test.dart';

/// Cross-language vectors, computed Dec 5, 2026 from the Python
/// reference implementation (kiroba/The-Omniverse,
/// core/engines/ed25519_rfc8032.py + OmniModCompiler.build_merkle_root
/// / sign_merkle_root). If any of these fail, the Dart and Python
/// wire formats have drifted — do not ship.
void main() {
  group('RFC 8032 test vector (TEST 1)', () {
    test('fixed seed derives the known public key', () async {
      final CreatorKey key = await CreatorKey.fromSeed(fromHex(
        '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60',
      ));
      expect(
        key.publicKeyHex,
        '0xd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a',
      );
      key.wipe();
    });

    test('empty-message signature matches RFC 8032 TEST 1', () async {
      final CreatorKey key = await CreatorKey.fromSeed(fromHex(
        '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60',
      ));
      final Uint8List sig = await key.sign(<int>[]);
      expect(
        toHex(sig),
        '0xe5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
        '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
      );
      key.wipe();
    });
  });

  group('creator key vector (seed = bytes 0..31)', () {
    const String seedHex =
        '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';
    const String pubHex =
        '0x03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8';

    test('public key and key_id match Python', () async {
      final CreatorKey key =
          await CreatorKey.fromSeed(fromHex(seedHex));
      expect(key.publicKeyHex, pubHex);
      expect(key.keyId, '56475aa75463474c');
      expect(key.fingerprint, '0x03a107bff3ce10be');
      key.wipe();
    });

    test('Merkle root matches the Python compiler', () {
      final Map<String, String> files = <String, String>{
        'assets/sprites/player.png':
            'f7d3c7b0d3eb06935370b4631c8c61beebc34c2c31f1d945888baac538861b77',
        'assets/audio/theme.ogg':
            '07e6fc49f7ec0d48c4daa0efd3d89efbe7b86d968cf504da95fef613882e9d0d',
        'manifest.json': kManifestPlaceholderHash,
      };
      expect(
        buildMerkleRoot(files),
        '0x544bbefbc0a11de39e82f83378a04b636dc22a370e306cd086b2985ead451d79',
      );
    });

    test('signature over the Merkle-root string matches Python', () async {
      const String merkleRoot =
          '0x544bbefbc0a11de39e82f83378a04b636dc22a370e306cd086b2985ead451d79';
      final CreatorKey key =
          await CreatorKey.fromSeed(fromHex(seedHex));
      final Uint8List sig = await key.signMerkleRoot(merkleRoot);
      expect(
        toHex(sig),
        '0x5dbc876a897ab69797cdb242f7d2d90def4563a4935a9034c55e05dfe6891b'
        '4690a047b3c4ee6a9054a9291624c886056229378c9d59ea0c94f4e6ec10380c0f',
      );
      // And the Python-produced signature verifies under the Dart key.
      expect(
        await CreatorKey.verifyMerkleRoot(
          merkleRootHex: merkleRoot,
          signature: fromHex(
            '0x5dbc876a897ab69797cdb242f7d2d90def4563a4935a9034c55e05dfe6891b'
            '4690a047b3c4ee6a9054a9291624c886056229378c9d59ea0c94f4e6ec10380c0f',
          ),
          publicKeyHex: pubHex,
        ),
        isTrue,
      );
      key.wipe();
    });
  });

  group('platform attestation vector (platform seed = bytes 32..63)', () {
    const String platformSeedHex =
        '202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f';
    const String platformPubHex =
        '0x29acbae141bccaf0b22e1a94d34d0bc7361e526d0bfe12c89794bc9322966dd7';

    test('platform public key matches Python', () async {
      final CreatorKey platformKey =
          await CreatorKey.fromSeed(fromHex(platformSeedHex));
      expect(platformKey.publicKeyHex, platformPubHex);
      platformKey.wipe();
    });

    test('attestation signature matches Python', () async {
      final CreatorKey creatorKey = await CreatorKey.fromSeed(
        fromHex(
          '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
        ),
      );
      final CreatorKey platformKey =
          await CreatorKey.fromSeed(fromHex(platformSeedHex));
      final AttestationRecord attestation = await AttestationRecord.issue(
        handle: 'kiro',
        creatorKey: creatorKey,
        platformKey: platformKey,
        issuedAt: '2026-12-05T10:30:00-06:00',
      );
      expect(attestation.toMap()['signature_ed25519'],
        '0x33a5e52920ca1ecb0fc3ca70697a2dc5943bcf8ae7b37a40929c8b8176f26317'
        '9d2ab869b15783fa5279aa16a2bdc3ffea5bd2cad31ad2942d0d0fc8318b8f03');
      expect(
        canonicalJson(attestation.unsignedMap),
        '{"creator_pubkey_ed25519":"0x03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8","handle":"kiro","issued_at":"2026-12-05T10:30:00-06:00","key_id":"56475aa75463474c","type":"creator-attestation","version":1}',
      );
      // And the Python-produced attestation verifies under the Dart key.
      expect(await attestation.verify(platformPubHex), isTrue);
      creatorKey.wipe();
      platformKey.wipe();
    });
  });

  group('key-revocation vector', () {
    test('revocation signature matches Python', () async {
      final CreatorKey creatorKey = await CreatorKey.fromSeed(
        fromHex(
          '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
        ),
      );
      final RevocationEvent event = await RevocationEvent.revokeKey(
        creatorKey: creatorKey,
        reason: 'key-compromised',
        revokedAt: '2026-12-05T11:00:00-06:00',
      );
      expect(event.toMap()['signature_ed25519'],
        '0x8d31215e27a77cb7ba1df4eb07d6aeb58f5a7c4697ca29205564e899a1cd62c8'
        '2d81ede4236eb33849e819f2265a1dadb5f6c73caee6680591b9409eb4b2e701');
      expect(
        canonicalJson(event.unsignedMap),
        '{"key_id":"56475aa75463474c","pubkey_ed25519":"0x03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8","reason":"key-compromised","revoked_at":"2026-12-05T11:00:00-06:00","type":"key-revocation","version":1}',
      );
      expect(await event.verify(), isTrue);
      creatorKey.wipe();
    });
  });
}
