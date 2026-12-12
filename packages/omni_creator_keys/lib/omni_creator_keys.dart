/// Creator key path for OmniStudio (Slice 1 gate).
///
/// How a creator gets a signing key and signs their item's manifest, with
/// Kiro signing as the platform attestation ("creator as maker, Kiro
/// signing it").
///
/// Rules this package enforces (spec omnistudio-creator-spec-2026-11-30
/// v0, §12, RULED Nov 30 2026):
/// - No creator private key in plaintext on disk, ever. v0 storage is
///   memory-only ([EphemeralKeyStore]); the key dies with the session.
/// - No real attestation before real signing: no package carries
///   HUMAN_VERIFIED on v0, and [verifyPackage] never returns `verified`
///   for an unsigned or unattested pack.
/// - Packages are data-only: [validatePackageEntries] rejects anything
///   not on the allow-list. Preview validates first, loads second, fail
///   closed.
/// - Revocation is a signed event, owner-only. [RevokedSet] is
///   append-only: there is no API to un-revoke.
///
/// Wire format is byte-identical to the Python reference compiler
/// (kiroba/The-Omniverse, core/engines/omni_mod_compiler.py): same Merkle
/// root (sorted `path:hash` pairs, SHA-256, `0x` + hex), same signature
/// input (the Merkle-root *string*, UTF-8, including the `0x` prefix),
/// same manifest fields (`schema_version`, `author.pubkey_ed25519`,
/// `integrity`, `signing`). Cross-language test vectors live in
/// test/cross_language_test.dart.
library omni_creator_keys;

export 'src/attestation.dart';
export 'src/canonical_json.dart';
export 'src/creator_key.dart';
export 'src/hex.dart';
export 'src/key_store.dart';
export 'src/manifest_signing.dart';
export 'src/merkle.dart';
export 'src/package_io.dart';
export 'src/package_validation.dart';
export 'src/platform_key.dart';
export 'src/revocation.dart';
export 'src/revocation_list.dart';
export 'src/verify.dart';
