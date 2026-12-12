import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;

import 'canonical_json.dart';
import 'creator_key.dart';
import 'hex.dart';

/// Platform attestation: Kiro signing as the platform.
///
/// "Creator as maker, Kiro signing it." The creator key proves *who
/// made the item* (the manifest signature); the attestation proves
/// *the platform vouches for that creator* (Kiro's platform key signs
/// a binding of handle -> creator public key). A verifier trusts a
/// pack only when both check out against the pinned platform public
/// key (see [kPinnedPlatformPublicKeyHex]).
///
/// The attestation is a signed record over canonical JSON:
/// ```json
/// {"creator_pubkey_ed25519":"0x...","handle":"kiro",
///  "issued_at":"2026-12-05T10:30:00-06:00","key_id":"...",
///  "type":"creator-attestation","version":1}
/// ```
/// The signature covers exactly those bytes (UTF-8). The record as
/// stored adds `"signature_ed25519"` alongside them.
///
/// Attestation is NOT identity verification of a human. It says the
/// platform issued this key for this handle, nothing more. No
/// HUMAN_VERIFIED badge follows from it on v0 (§12: no real
/// attestation before real signing — and this attestation is real
/// signing, so it is the first thing that may carry one, once the
/// platform key exists and is pinned).

/// A creator handle: lowercase, starts alphanumerically, up to 32
/// chars. ASCII-only so canonical JSON matches Python's exactly.
final RegExp kHandlePattern = RegExp(r'^[a-z0-9][a-z0-9._-]{0,31}$');

/// A platform attestation record: handle -> creator public key,
/// signed by the platform key.
class AttestationRecord {
  const AttestationRecord({
    required this.handle,
    required this.creatorPubkeyHex,
    required this.keyId,
    required this.issuedAt,
    required this.signatureHex,
  });

  /// Issues an attestation: the platform key signs the binding of
  /// [handle] to [creatorKey]'s public key. [issuedAt] is an ISO-8601
  /// timestamp string; pass it in so tests are deterministic.
  static Future<AttestationRecord> issue({
    required String handle,
    required CreatorKey creatorKey,
    required CreatorKey platformKey,
    required String issuedAt,
  }) async {
    if (!kHandlePattern.hasMatch(handle)) {
      throw ArgumentError('Invalid creator handle: $handle.');
    }
    // The creator key and the platform key must be two different
    // keys: the platform key signs attestation events only, never a
    // manifest, and an attestation signed by the creator key itself
    // is self-attestation, not platform attestation.
    if (creatorKey.publicKeyHex.toLowerCase() ==
        platformKey.publicKeyHex.toLowerCase()) {
      throw ArgumentError(
        'Creator key and platform key must be different keys: an '
        'attestation signed by the creator key itself is '
        'self-attestation.',
      );
    }
    final Map<String, Object?> unsigned = <String, Object?>{
      'creator_pubkey_ed25519': creatorKey.publicKeyHex,
      'handle': handle,
      'issued_at': issuedAt,
      'key_id': creatorKey.keyId,
      'type': 'creator-attestation',
      'version': 1,
    };
    final List<int> signature = await platformKey
        .sign(utf8.encode(canonicalJson(unsigned)));
    return AttestationRecord(
      handle: handle,
      creatorPubkeyHex: creatorKey.publicKeyHex,
      keyId: creatorKey.keyId,
      issuedAt: issuedAt,
      signatureHex: toHex(signature),
    );
  }

  /// Parses a record map (from a manifest's `attestation` block).
  /// Returns null when the shape is wrong.
  static AttestationRecord? fromMap(Map<String, Object?> map) {
    try {
      if (map['type'] != 'creator-attestation' || map['version'] != 1) {
        return null;
      }
      final String handle = map['handle'] as String;
      final String pubkey = map['creator_pubkey_ed25519'] as String;
      final String keyId = map['key_id'] as String;
      final String issuedAt = map['issued_at'] as String;
      final String signature = map['signature_ed25519'] as String;
      return AttestationRecord(
        handle: handle,
        creatorPubkeyHex: pubkey,
        keyId: keyId,
        issuedAt: issuedAt,
        signatureHex: signature,
      );
    } catch (_) {
      return null;
    }
  }

  final String handle;
  final String creatorPubkeyHex;
  final String keyId;
  final String issuedAt;
  final String signatureHex;

  /// The signed payload: the record without its signature, as
  /// canonical JSON.
  Map<String, Object?> get unsignedMap => <String, Object?>{
        'creator_pubkey_ed25519': creatorPubkeyHex,
        'handle': handle,
        'issued_at': issuedAt,
        'key_id': keyId,
        'type': 'creator-attestation',
        'version': 1,
      };

  /// The full record, signature included, as it is stored in the
  /// manifest.
  Map<String, Object?> toMap() => <String, Object?>{
        ...unsignedMap,
        'signature_ed25519': signatureHex,
      };

  /// Verifies this record against the platform public key. Fails
  /// closed: a null platform key (none pinned yet) never verifies,
  /// and any malformed field verifies as false, never throws.
  Future<bool> verify(String? platformPublicKeyHex) async {
    if (platformPublicKeyHex == null) return false;
    if (!kHandlePattern.hasMatch(handle)) return false;
    if (!isHex(creatorPubkeyHex, 32)) return false;
    if (!isHex(signatureHex, 64)) return false;
    final List<int> signature;
    try {
      signature = fromHex(signatureHex);
    } catch (_) {
      return false;
    }
    final bool sigOk = await CreatorKey.verify(
      message: utf8.encode(canonicalJson(unsignedMap)),
      signature: signature,
      publicKeyHex: platformPublicKeyHex,
    );
    if (!sigOk) return false;
    // The key_id must be the one derived from the attested pubkey —
    // a record that binds a handle to a mismatched id is refused.
    final String derivedId;
    try {
      derivedId = _keyIdFor(creatorPubkeyHex);
    } catch (_) {
      return false;
    }
    return derivedId == keyId;
  }
}

String _keyIdFor(String pubkeyHex) {
  // SHA-256 over the raw pubkey bytes, first 16 hex chars — same as
  // CreatorKey.keyId. Implemented here to avoid needing a key object.
  final List<int> pub = fromHex(pubkeyHex);
  if (pub.length != 32) throw const FormatException('Bad pubkey length.');
  return sha256.convert(pub).toString().substring(0, 16);
}
