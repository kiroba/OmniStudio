// Builds a signed sample pack with the fixed test-vector keys, for the
// Python cross-check (verify_mod_package). NOT part of the package API.
import 'dart:io';
import 'dart:typed_data';

import 'package:omni_creator_keys/omni_creator_keys.dart';

Future<void> main() async {
  final CreatorKey creator = await CreatorKey.fromSeed(fromHex(
    '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
  ));
  final CreatorKey platform = await CreatorKey.fromSeed(fromHex(
    '202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f',
  ));
  final Map<String, List<int>> files = <String, List<int>>{
    'assets/sprites/blunt.png': 'PNGDATA-blunt'.codeUnits,
    'assets/audio/blunt.ogg': 'OGGDATA-blunt'.codeUnits,
  };
  final Map<String, String> hashes = <String, String>{
    for (final e in files.entries) e.key: sha256Hex(e.value),
  };
  hashes['manifest.json'] = kManifestPlaceholderHash;
  final AttestationRecord att = await AttestationRecord.issue(
    handle: 'kiro',
    creatorKey: creator,
    platformKey: platform,
    issuedAt: '2026-12-05T10:30:00-06:00',
  );
  final Map<String, Object?> manifest = await signManifest(
    manifest: <String, Object?>{
      'schema_version': '1.0.0',
      'mod_id': 'omnimod.kiro.blunt',
      'version': '0.1.0',
      'title': 'The Blunt',
      'author': <String, Object?>{'handle': 'kiro'},
    },
    fileHashes: hashes,
    key: creator,
    attestation: att,
  );
  final Uint8List bytes =
      buildPackageArchive(manifest: manifest, files: files);
  await File('/tmp/dart_signed_pack.omnimod').writeAsBytes(bytes);
  print('wrote /tmp/dart_signed_pack.omnimod (${bytes.length} bytes)');
  print('merkle: ${manifest['integrity']}');
  creator.wipe();
  platform.wipe();
}
