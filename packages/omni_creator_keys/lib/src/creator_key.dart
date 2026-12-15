import 'dart:convert' show utf8;
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' show sha256;

import 'hex.dart';

/// A creator's Ed25519 signing key.
///
/// The key is a 32-byte seed. The seed lives in memory only and is never
/// exposed: there is no getter for it, no `toJson`, no file format in v0.
/// The only things that leave this object are the public key and
/// signatures. Call [wipe] when the session ends; it zeroes the seed
/// bytes and destroys the key pair.
///
/// Key identity:
/// - `publicKeyHex` — `0x` + 64 lowercase hex chars (the manifest form).
/// - [keyId] — first 16 hex chars of SHA-256 over the 32 raw public-key
///   bytes. Short, stable, safe to show and to use as a file/key id.
/// - [fingerprint] — `0x` + first 16 hex chars of the public key, for
///   display (same 18-char shape the Studio shell used to show).
class CreatorKey {
  CreatorKey._(this._seed, this._pair, this._publicKeyBytes);

  final Uint8List _seed;
  final KeyPair _pair;
  final Uint8List _publicKeyBytes;
  bool _wiped = false;

  /// Generates a fresh key from [Random.secure].
  static Future<CreatorKey> generate() async {
    final Uint8List seed =
        Uint8List.fromList(List<int>.generate(32, (_) => Random.secure().nextInt(256)));
    return CreatorKey.fromSeed(seed);
  }

  /// Rebuilds the key pair from a 32-byte [seed]. Throws [ArgumentError]
  /// unless the seed is exactly 32 bytes. The caller keeps owning its
  /// copy of [seed]; this object copies it, and [wipe] zeroes only this
  /// object's copy.
  static Future<CreatorKey> fromSeed(List<int> seed) async {
    if (seed.length != 32) {
      throw ArgumentError(
        'Ed25519 seed must be exactly 32 bytes, got ${seed.length}.',
      );
    }
    final Uint8List seedCopy = Uint8List.fromList(seed);
    final KeyPair pair = await Ed25519().newKeyPairFromSeed(seedCopy);
    final PublicKey pub = await pair.extractPublicKey();
    // Ed25519 always yields a SimplePublicKey, which carries the raw
    // 32 bytes. Cast (rather than re-derive) so a wrong key type fails
    // loudly here instead of silently elsewhere.
    final List<int> pubBytes = (pub as SimplePublicKey).bytes;
    return CreatorKey._(
      seedCopy,
      pair,
      Uint8List.fromList(pubBytes),
    );
  }

  /// Derives the public key for a [seed] without keeping the key.
  /// Used by verification paths that only need a pubkey.
  static Future<Uint8List> publicKeyForSeed(List<int> seed) async {
    final CreatorKey key = await CreatorKey.fromSeed(seed);
    try {
      return key.publicKeyBytes;
    } finally {
      key.wipe();
    }
  }

  /// The 32 raw public-key bytes.
  Uint8List get publicKeyBytes {
    _checkAlive();
    return Uint8List.fromList(_publicKeyBytes);
  }

  /// `0x` + 64 lowercase hex chars. This is what the manifest stamps
  /// into `author.pubkey_ed25519` — always the key that actually signed.
  String get publicKeyHex => toHex(publicKeyBytes);

  /// First 16 hex chars of SHA-256 over the raw public-key bytes.
  String get keyId =>
      sha256.convert(publicKeyBytes).toString().substring(0, 16);

  /// `0x` + first 16 hex chars of the public key, for display.
  String get fingerprint => publicKeyHex.substring(0, 18);

  /// Signs [message] (raw bytes) with this key. Returns the 64-byte
  /// Ed25519 signature. The message for a manifest is the Merkle-root
  /// *string* encoded as UTF-8 — see [signMerkleRoot].
  Future<Uint8List> sign(List<int> message) async {
    _checkAlive();
    final Signature sig =
        await Ed25519().sign(message, keyPair: _pair);
    return Uint8List.fromList(sig.bytes);
  }

  /// Signs a Merkle root exactly the way the Python reference compiler
  /// does: the `0x...` root string, UTF-8 encoded, including the `0x`
  /// prefix. Byte-identical signatures across Python and Dart follow
  /// from this and from Ed25519 being deterministic (RFC 8032).
  Future<Uint8List> signMerkleRoot(String merkleRootHex) =>
      sign(utf8.encode(merkleRootHex));

  /// Verifies a [signature] over [message] under [publicKeyHex].
  /// Never throws: malformed inputs verify as false.
  static Future<bool> verify({
    required List<int> message,
    required List<int> signature,
    required String publicKeyHex,
  }) async {
    try {
      if (signature.length != 64) return false;
      final List<int> pub = fromHex(publicKeyHex);
      if (pub.length != 32) return false;
      final Signature sig = Signature(
        signature,
        publicKey: SimplePublicKey(pub, type: KeyPairType.ed25519),
      );
      return await Ed25519().verify(message, signature: sig);
    } catch (_) {
      return false;
    }
  }

  /// Verifies a signature over a Merkle-root string.
  static Future<bool> verifyMerkleRoot({
    required String merkleRootHex,
    required List<int> signature,
    required String publicKeyHex,
  }) =>
      verify(
        message: utf8.encode(merkleRootHex),
        signature: signature,
        publicKeyHex: publicKeyHex,
      );

  /// Zeroes the seed bytes in memory and destroys the key pair. The
  /// object is unusable after this; every method throws [StateError].
  void wipe() {
    if (_wiped) return;
    _wiped = true;
    _seed.fillRange(0, _seed.length, 0);
    _pair.destroy();
  }

  /// True after [wipe].
  bool get isWiped => _wiped;

  void _checkAlive() {
    if (_wiped) throw StateError('CreatorKey has been wiped.');
  }
}
