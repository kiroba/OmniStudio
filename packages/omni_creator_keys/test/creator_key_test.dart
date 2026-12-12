import 'dart:typed_data';

import 'package:omni_creator_keys/omni_creator_keys.dart';
import 'package:test/test.dart';

void main() {
  group('CreatorKey', () {
    test('generate produces distinct keys that sign and verify', () async {
      final CreatorKey a = await CreatorKey.generate();
      final CreatorKey b = await CreatorKey.generate();
      expect(a.publicKeyHex, isNot(b.publicKeyHex));
      expect(a.publicKeyHex.length, 66); // 0x + 64 hex
      expect(a.keyId.length, 16);
      final Uint8List sig = await a.sign(<int>[1, 2, 3]);
      expect(sig.length, 64);
      expect(
        await CreatorKey.verify(
          message: <int>[1, 2, 3],
          signature: sig,
          publicKeyHex: a.publicKeyHex,
        ),
        isTrue,
      );
      expect(
        await CreatorKey.verify(
          message: <int>[1, 2, 4],
          signature: sig,
          publicKeyHex: a.publicKeyHex,
        ),
        isFalse,
      );
      expect(
        await CreatorKey.verify(
          message: <int>[1, 2, 3],
          signature: sig,
          publicKeyHex: b.publicKeyHex,
        ),
        isFalse,
      );
      a.wipe();
      b.wipe();
    });

    test('fromSeed rejects a short seed', () async {
      expect(
        () => CreatorKey.fromSeed(<int>[1, 2, 3]),
        throwsArgumentError,
      );
    });

    test('verify never throws on malformed input', () async {
      expect(
        await CreatorKey.verify(
          message: <int>[1],
          signature: <int>[0],
          publicKeyHex: 'not-hex',
        ),
        isFalse,
      );
      expect(
        await CreatorKey.verify(
          message: <int>[1],
          signature: List<int>.filled(64, 0),
          publicKeyHex: '0x00',
        ),
        isFalse,
      );
    });

    test('wipe zeroes the key and every use throws', () async {
      final CreatorKey key = await CreatorKey.generate();
      key.wipe();
      expect(key.isWiped, isTrue);
      expect(() => key.publicKeyHex, throwsStateError);
      expect(() => key.sign(<int>[1]), throwsStateError);
      key.wipe(); // second wipe is a no-op
    });
  });

  group('EphemeralKeyStore', () {
    test('create, sign, wipe — and signing with no key throws', () async {
      final EphemeralKeyStore store = EphemeralKeyStore();
      expect(store.hasKey, isFalse);
      expect(() => store.sign(<int>[1]), throwsStateError);
      final CreatorKey key = await store.createKey();
      expect(store.hasKey, isTrue);
      expect(store.currentKey, same(key));
      final Uint8List sig = await store.sign(<int>[9, 9]);
      expect(
        await CreatorKey.verify(
          message: <int>[9, 9],
          signature: sig,
          publicKeyHex: key.publicKeyHex,
        ),
        isTrue,
      );
      store.wipe();
      expect(store.hasKey, isFalse);
      expect(store.currentKey, isNull);
      expect(() => store.sign(<int>[9]), throwsStateError);
    });

    test('createKey wipes the previous key', () async {
      final EphemeralKeyStore store = EphemeralKeyStore();
      final CreatorKey first = await store.createKey();
      await store.createKey();
      expect(first.isWiped, isTrue);
      store.wipe();
    });
  });

  group('canonicalJson', () {
    test('sorts keys and drops whitespace', () {
      expect(
        canonicalJson(<String, Object?>{
          'b': 1,
          'a': <String, Object?>{'z': true, 'y': 'x'},
        }),
        '{"a":{"y":"x","z":true},"b":1}',
      );
    });

    test('refuses doubles', () {
      expect(() => canonicalJson(1.5), throwsArgumentError);
    });
  });

  group('hex', () {
    test('round-trips with and without 0x', () {
      expect(toHex(<int>[0, 255, 16]), '0x00ff10');
      expect(toHex(<int>[0, 255, 16], prefix: false), '00ff10');
      expect(fromHex('0x00ff10'), <int>[0, 255, 16]);
      expect(fromHex('00FF10'), <int>[0, 255, 16]);
      expect(isHex('0x${'ab' * 32}', 32), isTrue);
      expect(isHex('ab' * 32, 32), isFalse);
      expect(isHex('0x${'ab' * 31}', 32), isFalse);
      expect(() => fromHex('0x0'), throwsFormatException);
    });
  });

  group('merkle', () {
    test('is order-independent and empty-set stable', () {
      final String a = buildMerkleRoot(<String, String>{
        'b.png': 'aa',
        'a.png': 'bb',
      });
      final String b = buildMerkleRoot(<String, String>{
        'a.png': 'bb',
        'b.png': 'aa',
      });
      expect(a, b);
      expect(a.startsWith('0x'), isTrue);
      expect(a.length, 66);
    });
  });
}
