import 'dart:typed_data';

import 'creator_key.dart';

/// Where a creator private key lives.
///
/// §12 rule 6 (RULED): keys live in the enclave when it exists; until
/// then nowhere persistent — no creator private key in plaintext on disk,
/// ever. This interface is the seam: the compiler and the Studio shell
/// code against it, never against a concrete store, so the enclave
/// implementation can replace the v0 one without touching callers.
///
/// Implementations:
/// - [EphemeralKeyStore] (v0, the only one): memory only. The key dies
///   with the session. Closing Studio without a key means re-issuance:
///   a new keypair, a new attestation. Packs signed by the old key keep
///   verifying — signatures don't expire — but nothing new can be signed
///   with it, and it cannot be owner-revoked either, because the key is
///   gone. That is the honest cost of "nowhere persistent"; see the
///   report's open questions for the encrypted-backup ruling.
/// - `EnclaveKeyStore` (NOT built — needs the platform enclave):
///   Windows CNG / macOS Keychain / Android Keystore via platform
///   channels, key non-exportable, signing inside the enclave.
abstract class CreatorKeyStore {
  /// The key held right now, or null when no key is loaded.
  CreatorKey? get currentKey;

  /// True when a key is loaded.
  bool get hasKey => currentKey != null;

  /// Generates a fresh key and holds it. Any previously held key is
  /// wiped first. The seed is never written anywhere by this call.
  Future<CreatorKey> createKey();

  /// Signs [message] with the held key. Throws [StateError] when no
  /// key is loaded.
  Future<Uint8List> sign(List<int> message);

  /// Wipes the held key from memory. After this the store holds nothing.
  void wipe();
}

/// The v0 key store: memory only, nothing persistent.
///
/// The seed is held in one [CreatorKey] object and nowhere else. No
/// file, no log line, no snapshot, no preferences entry ever receives
/// it. The Studio API snapshot deliberately excludes key material (see
/// lib/main.dart), and this store gives it nothing to leak.
class EphemeralKeyStore implements CreatorKeyStore {
  CreatorKey? _key;

  @override
  CreatorKey? get currentKey => _key;

  @override
  bool get hasKey => _key != null && !_key!.isWiped;

  @override
  Future<CreatorKey> createKey() async {
    wipe();
    _key = await CreatorKey.generate();
    return _key!;
  }

  @override
  Future<Uint8List> sign(List<int> message) async {
    final CreatorKey? key = _key;
    if (key == null || key.isWiped) {
      throw StateError(
        'No creator key loaded: create a creator key before signing.',
      );
    }
    return key.sign(message);
  }

  @override
  void wipe() {
    _key?.wipe();
    _key = null;
  }
}
