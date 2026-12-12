import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;

import 'canonical_json.dart';
import 'creator_key.dart';
import 'hex.dart';

/// Revocation: a signed event, owner-only, no un-revoke.
///
/// A revocation is an event the owner signs with the key being revoked
/// (or, for a pack, with the key that signed the pack). That is what
/// makes it owner-only: only the holder of the private key can produce
/// the signature, so nobody else can revoke someone else's key or pack.
///
/// Two event types:
/// - `key-revocation` — the key is dead. Every pack under it is refused.
/// - `package-revocation` — one pack is dead, by its Merkle root. The
///   key stays live for other packs.
///
/// No un-revoke: [RevokedSet] has no remove API at all. A revoked hash
/// stays refused. If a revocation was a mistake, the remedy is a new
/// key and a new attestation — never editing the revoked set.
///
/// The one case revocation cannot cover: a lost key. The owner cannot
/// sign without the key, so a lost key cannot be owner-revoked. The
/// fallback is platform attestation withdrawal (Kiro withdraws the
/// attestation for that key_id); packs already distributed and
/// verified against the bare pubkey would still pass, which is a known
/// limitation — see the report's open questions.

/// Reasons a revocation may carry. Free text is allowed but must be
/// ASCII (canonical JSON must match Python's exactly).
const Set<String> kRevocationReasons = <String>{
  'key-compromised',
  'key-lost',
  'key-retired',
  'pack-withdrawn',
  'pack-defective',
  'other',
};

/// One revocation event.
class RevocationEvent {
  const RevocationEvent({
    required this.type,
    required this.keyId,
    required this.pubkeyHex,
    required this.merkleRoot,
    required this.reason,
    required this.revokedAt,
    required this.signatureHex,
  });

  /// Issues a key revocation, signed by the key being revoked.
  static Future<RevocationEvent> revokeKey({
    required CreatorKey creatorKey,
    required String reason,
    required String revokedAt,
  }) async {
    _checkReason(reason);
    final Map<String, Object?> unsigned = <String, Object?>{
      'key_id': creatorKey.keyId,
      'pubkey_ed25519': creatorKey.publicKeyHex,
      'reason': reason,
      'revoked_at': revokedAt,
      'type': 'key-revocation',
      'version': 1,
    };
    final List<int> signature =
        await creatorKey.sign(utf8.encode(canonicalJson(unsigned)));
    return RevocationEvent(
      type: 'key-revocation',
      keyId: creatorKey.keyId,
      pubkeyHex: creatorKey.publicKeyHex,
      merkleRoot: null,
      reason: reason,
      revokedAt: revokedAt,
      signatureHex: toHex(signature),
    );
  }

  /// Issues a pack revocation, signed by the key that signed the pack.
  static Future<RevocationEvent> revokePackage({
    required CreatorKey creatorKey,
    required String merkleRoot,
    required String reason,
    required String revokedAt,
  }) async {
    _checkReason(reason);
    if (!isHex(merkleRoot, 32)) {
      throw ArgumentError('merkleRoot must be 0x + 64 hex chars.');
    }
    final Map<String, Object?> unsigned = <String, Object?>{
      'key_id': creatorKey.keyId,
      'merkle_root': merkleRoot,
      'pubkey_ed25519': creatorKey.publicKeyHex,
      'reason': reason,
      'revoked_at': revokedAt,
      'type': 'package-revocation',
      'version': 1,
    };
    final List<int> signature =
        await creatorKey.sign(utf8.encode(canonicalJson(unsigned)));
    return RevocationEvent(
      type: 'package-revocation',
      keyId: creatorKey.keyId,
      pubkeyHex: creatorKey.publicKeyHex,
      merkleRoot: merkleRoot,
      reason: reason,
      revokedAt: revokedAt,
      signatureHex: toHex(signature),
    );
  }

  /// Parses an event map. Returns null when the shape is wrong.
  static RevocationEvent? fromMap(Map<String, Object?> map) {
    try {
      final String type = map['type'] as String;
      if (type != 'key-revocation' && type != 'package-revocation') {
        return null;
      }
      if (map['version'] != 1) return null;
      return RevocationEvent(
        type: type,
        keyId: map['key_id'] as String,
        pubkeyHex: map['pubkey_ed25519'] as String,
        merkleRoot: map['merkle_root'] as String?,
        reason: map['reason'] as String,
        revokedAt: map['revoked_at'] as String,
        signatureHex: map['signature_ed25519'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  static void _checkReason(String reason) {
    if (!kRevocationReasons.contains(reason)) {
      throw ArgumentError(
        'Unknown revocation reason: $reason '
        '(known: ${kRevocationReasons.join(', ')}).',
      );
    }
  }

  /// `key-revocation` or `package-revocation`.
  final String type;

  /// The key this event is about.
  final String keyId;

  /// The public key of the key this event is about.
  final String pubkeyHex;

  /// The pack this event revokes (package-revocation only).
  final String? merkleRoot;

  final String reason;
  final String revokedAt;
  final String signatureHex;

  /// The signed payload: the event without its signature.
  Map<String, Object?> get unsignedMap {
    final Map<String, Object?> map = <String, Object?>{
      'key_id': keyId,
      'pubkey_ed25519': pubkeyHex,
      'reason': reason,
      'revoked_at': revokedAt,
      'type': type,
      'version': 1,
    };
    if (merkleRoot != null) map['merkle_root'] = merkleRoot!;
    return map;
  }

  /// The full event, signature included, as stored/distributed.
  Map<String, Object?> toMap() => <String, Object?>{
        ...unsignedMap,
        'signature_ed25519': signatureHex,
      };

  /// Verifies the event: the signature must check out under
  /// [pubkeyHex] itself — that is the owner-only rule — and the
  /// key_id must be the one derived from that pubkey. Never throws.
  Future<bool> verify() async {
    if (!isHex(pubkeyHex, 32)) return false;
    if (!isHex(signatureHex, 64)) return false;
    if (type == 'package-revocation' &&
        (merkleRoot == null || !isHex(merkleRoot!, 32))) {
      return false;
    }
    List<int> signature;
    try {
      signature = fromHex(signatureHex);
    } catch (_) {
      return false;
    }
    final bool sigOk = await CreatorKey.verify(
      message: utf8.encode(canonicalJson(unsignedMap)),
      signature: signature,
      publicKeyHex: pubkeyHex,
    );
    if (!sigOk) return false;
    try {
      final List<int> pub = fromHex(pubkeyHex);
      final String derived =
          sha256.convert(pub).toString().substring(0, 16);
      return derived == keyId;
    } catch (_) {
      return false;
    }
  }
}

/// The revoked set: everything the verifier refuses.
///
/// Append-only by construction — there is no remove API. A revoked
/// hash stays refused. The set itself is public data (key ids, Merkle
/// roots, no secrets) and serialises to plain JSON for distribution
/// alongside packs:
///
/// ```json
/// {"key_ids": ["56475aa75463474c"], "merkle_roots": ["0x..."]}
/// ```
class RevokedSet {
  RevokedSet({Set<String>? keyIds, Set<String>? merkleRoots})
      : _keyIds = keyIds ?? <String>{},
        _merkleRoots = merkleRoots ?? <String>{};

  final Set<String> _keyIds;
  final Set<String> _merkleRoots;

  /// Applies a [RevocationEvent] after verifying it. Returns false
  /// (and changes nothing) when the event does not verify — an
  /// unverified revocation never lands in the set.
  Future<bool> apply(RevocationEvent event) async {
    if (!await event.verify()) return false;
    if (event.type == 'key-revocation') {
      _keyIds.add(event.keyId);
    } else {
      _merkleRoots.add(event.merkleRoot!);
    }
    return true;
  }

  /// True when [keyId] was revoked. There is no way to unset this.
  bool isRevokedKey(String keyId) => _keyIds.contains(keyId);

  /// True when the pack with this [merkleRoot] was revoked.
  bool isRevokedPackage(String merkleRoot) =>
      _merkleRoots.contains(merkleRoot);

  /// Public JSON form, for storage and distribution.
  Map<String, Object?> toJson() => <String, Object?>{
        'key_ids': _keyIds.toList()..sort(),
        'merkle_roots': _merkleRoots.toList()..sort(),
      };

  /// Parses the public JSON form. Malformed input throws
  /// [FormatException].
  static RevokedSet fromJson(Map<String, Object?> json) {
    final List<Object?> keyIds = json['key_ids'] as List<Object?>? ?? <Object?>[];
    final List<Object?> roots =
        json['merkle_roots'] as List<Object?>? ?? <Object?>[];
    return RevokedSet(
      keyIds: keyIds.map((e) => e.toString()).toSet(),
      merkleRoots: roots.map((e) => e.toString()).toSet(),
    );
  }
}
