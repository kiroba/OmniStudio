import 'dart:convert' show utf8;

import 'canonical_json.dart';
import 'creator_key.dart';
import 'hex.dart';
import 'revocation.dart';

/// The published signed revocation list (ruling 3, Dec 11 2026).
///
/// Revocation travels two ways: mesh events ([RevocationEvent],
/// owner-signed) and this published list — a timestamped snapshot of
/// the revoked set, signed by the platform key, that a verifier
/// fetches before trusting a pack it has not seen before.
///
/// Freshness is part of the ruling:
/// - [kRevocationMaxStalenessSeconds] = 86400 (24 hours): a list
///   older than that is stale.
/// - [kRevocationGraceSeconds] = 0 for NEW verification: a stale
///   list fails closed — new verification refuses rather than
///   trusting a pack against yesterday's revocations.
/// - Existing installs are NOT bricked by a stale check: a pack
///   already installed and verified is not refused solely because
///   the list aged. That distinction is the caller's: use
///   [RevocationList.isFreshForNewVerification] to gate new
///   verification, and treat staleness as a warning (refresh the
///   list) for packs already in place. A pack actually on the list
///   is refused either way (§12.5) — staleness never un-revokes.
///
/// Until the platform key exists and is pinned (bootstrap ceremony,
/// ruling 2 — not yet run), [RevocationList.verify] fails closed:
/// an unsigned or unverifiable list proves nothing.

/// How old a published revocation list may be before it is stale:
/// 24 hours (ruling 3).
const int kRevocationMaxStalenessSeconds = 86400;

/// Extra freshness grace for new verification: none (ruling 3).
/// A stale list fails closed immediately.
const int kRevocationGraceSeconds = 0;

/// A signed, timestamped snapshot of the revoked set.
class RevocationList {
  const RevocationList({
    required this.issuedAt,
    required this.keyIds,
    required this.merkleRoots,
    required this.signatureHex,
  });

  /// Issues a list: the platform key signs the snapshot of [set] at
  /// [issuedAt] (ISO-8601; pass it in so tests are deterministic).
  static Future<RevocationList> issue({
    required RevokedSet set,
    required CreatorKey platformKey,
    required String issuedAt,
  }) async {
    final Map<String, Object?> json = set.toJson();
    final List<String> keyIds =
        (json['key_ids']! as List<Object?>).cast<String>();
    final List<String> roots =
        (json['merkle_roots']! as List<Object?>).cast<String>();
    final RevocationList unsigned = RevocationList(
      issuedAt: issuedAt,
      keyIds: keyIds,
      merkleRoots: roots,
      signatureHex: '',
    );
    final List<int> signature =
        await platformKey.sign(utf8.encode(canonicalJson(unsigned.unsignedMap)));
    return RevocationList(
      issuedAt: issuedAt,
      keyIds: keyIds,
      merkleRoots: roots,
      signatureHex: toHex(signature),
    );
  }

  /// Parses a list map. Returns null when the shape is wrong.
  static RevocationList? fromMap(Map<String, Object?> map) {
    try {
      if (map['type'] != 'revocation-list' || map['version'] != 1) {
        return null;
      }
      return RevocationList(
        issuedAt: map['issued_at'] as String,
        keyIds: (map['key_ids'] as List<Object?>)
            .map((Object? e) => e as String)
            .toList(),
        merkleRoots: (map['merkle_roots'] as List<Object?>)
            .map((Object? e) => e as String)
            .toList(),
        signatureHex: map['signature_ed25519'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  /// ISO-8601 issue time of this snapshot.
  final String issuedAt;

  /// Revoked key ids, sorted.
  final List<String> keyIds;

  /// Revoked pack Merkle roots, sorted.
  final List<String> merkleRoots;

  /// Platform signature over [unsignedMap], `0x` + hex.
  final String signatureHex;

  /// The signed payload: the list without its signature.
  Map<String, Object?> get unsignedMap => <String, Object?>{
        'issued_at': issuedAt,
        'key_ids': List<String>.from(keyIds)..sort(),
        'merkle_roots': List<String>.from(merkleRoots)..sort(),
        'type': 'revocation-list',
        'version': 1,
      };

  /// The full list, signature included, as published.
  Map<String, Object?> toMap() => <String, Object?>{
        ...unsignedMap,
        'signature_ed25519': signatureHex,
      };

  /// The revoked set this list carries.
  RevokedSet get revokedSet => RevokedSet(
        keyIds: keyIds.toSet(),
        merkleRoots: merkleRoots.toSet(),
      );

  /// Verifies the platform signature. Fails closed: a null platform
  /// key (none pinned yet) never verifies, and malformed fields
  /// verify as false, never throw.
  Future<bool> verify(String? platformPublicKeyHex) async {
    if (platformPublicKeyHex == null) return false;
    if (!isHex(signatureHex, 64)) return false;
    if (DateTime.tryParse(issuedAt) == null) return false;
    List<int> signature;
    try {
      signature = fromHex(signatureHex);
    } catch (_) {
      return false;
    }
    return CreatorKey.verify(
      message: utf8.encode(canonicalJson(unsignedMap)),
      signature: signature,
      publicKeyHex: platformPublicKeyHex,
    );
  }

  /// Age of this list at [now]. Negative when [issuedAt] is in the
  /// future (clock skew); callers treat that as fresh, not stale.
  Duration age(DateTime now) {
    final DateTime? issued = DateTime.tryParse(issuedAt);
    if (issued == null) return const Duration(days: 36500);
    return now.toUtc().difference(issued.toUtc());
  }

  /// True when this list may back a NEW verification at [now]:
  /// age within max staleness plus grace (ruling 3: 24h + 0).
  /// False means fail closed for new verification. It does not
  /// mean already-installed packs get refused — see the library
  /// comment for that distinction.
  bool isFreshForNewVerification(
    DateTime now, {
    int maxStalenessSeconds = kRevocationMaxStalenessSeconds,
    int graceSeconds = kRevocationGraceSeconds,
  }) {
    final int limit = maxStalenessSeconds + graceSeconds;
    return age(now).inSeconds <= limit;
  }
}
