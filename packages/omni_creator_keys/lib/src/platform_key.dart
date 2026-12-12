/// The pinned platform public key.
///
/// This is the public half of Kiro's platform key — the key that signs
/// creator attestations ("creator as maker, Kiro signing it"). The
/// verifier checks every attestation against this value; a pack whose
/// attestation does not verify under it is never `verified`.
///
/// v0: `null`. No platform key has been issued yet — issuing it is a
/// one-time bootstrap ceremony on Kiro's own machine (generate the
/// keypair, publish ONLY this public half here, keep the private half
/// session-only until the enclave exists). Until this constant holds
/// the real public key, [AttestationRecord.verify] and [verifyPackage]
/// fail closed on every attestation. That is deliberate: a placeholder
/// key must never stand in for the platform.
///
/// Kiro's LPE key is NOT this key. It lives only in the old LPE build,
/// has no export, and has signed exactly one thing (the Nov 10
/// profile). It stays where it is.
library;

/// The platform public key, `0x` + 64 lowercase hex chars, or null
/// when no platform key has been issued yet.
const String? kPinnedPlatformPublicKeyHex = null;
