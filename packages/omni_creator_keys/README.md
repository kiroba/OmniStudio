# omni_creator_keys

Creator key path for OmniStudio — the gate for Slice 1 (the blunt).
Pure Dart, no Flutter SDK: `dart test` runs it.

## What it is

How a creator gets a signing key and signs their item's manifest, with
Kiro signing as the platform attestation: **creator as maker, Kiro
signing it.**

1. **Issuance** — `CreatorKey.generate()` makes an Ed25519 keypair
   (32-byte seed, RFC 8032) on the creator's own machine. Nothing is
   generated server-side and nothing is transmitted. Kiro's platform
   key signs an `AttestationRecord` binding handle → creator pubkey
   (`AttestationRecord.issue`).
2. **Storage** — `CreatorKeyStore` is the seam. v0 ships one
   implementation, `EphemeralKeyStore`: memory only, wiped on session
   end. No creator private key in plaintext on disk, ever (§12 rule 6).
   The enclave implementation replaces it later without touching
   callers.
3. **Signing** — `signManifest` hashes the pack, builds the Merkle
   root, signs the root string, and stamps `author.pubkey_ed25519`
   from the key that actually signed. Wire format is byte-identical
   to the Python reference compiler (`kiroba/The-Omniverse`,
   `core/engines/omni_mod_compiler.py`); `unsignedManifest` is the
   honest unsigned path.
4. **Verification** — `verifyPackageBytes` checks, in order: zip +
   manifest, `schema_version`, data-only allow-list, file hashes,
   Merkle root, signature under the stamped pubkey, platform
   attestation under the pinned platform key, revocation. Fail closed
   at the first failure, with a reason.
5. **Revocation** — `RevocationEvent` (key or pack), signed by the
   owner; `RevokedSet` applies verified events and is append-only.
   There is no remove API: a revoked hash stays refused.

## What is still a stand-in

- **No platform key yet.** `kPinnedPlatformPublicKeyHex` is `null`
  until the bootstrap ceremony issues Kiro's platform key and pins
  its public half. Until then every attestation fails closed — by
  design, never by placeholder.
- **No enclave yet.** Keys are session-only. Close Studio, lose the
  key: re-issue, re-attest. Packs already signed keep verifying.
- **No HUMAN_VERIFIED on v0.** Attestation is platform vouching for
  a handle→key binding, not identity verification of a human.
- **No encrypted backup yet.** A passphrase-encrypted key file is
  designed but not built, pending a ruling on whether ciphertext on
  disk is consistent with §12 rule 6.

## Verify by hand

```sh
cd packages/omni_creator_keys
dart pub get
dart analyze
dart test
```

The cross-language test (`test/cross_language_test.dart`) asserts
Dart reproduces the Python compiler's vectors exactly: same pubkey
for a fixed seed, same Merkle root, same signature over the root
string, same attestation and revocation signatures. Vectors were
computed from the Python implementation on Dec 5, 2026; see
`test/cross_language_test.dart` for the values.
