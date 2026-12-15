/// Hex helpers. Public keys and signatures are `0x` + lowercase hex
/// everywhere in the manifest, matching the Python reference compiler.
library;

/// Encodes [bytes] as lowercase hex, with a `0x` prefix when [prefix]
/// is true (the default — manifest form).
String toHex(List<int> bytes, {bool prefix = true}) {
  final StringBuffer out = StringBuffer();
  if (prefix) out.write('0x');
  for (final int b in bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

/// Decodes a hex string with an optional `0x` prefix. Throws
/// [FormatException] on odd length or non-hex characters.
List<int> fromHex(String value) {
  String v = value.trim().toLowerCase();
  if (v.startsWith('0x')) v = v.substring(2);
  if (v.length.isOdd) {
    throw FormatException('Odd-length hex string: $value');
  }
  if (v.isEmpty) return <int>[];
  final List<int> out = <int>[];
  for (int i = 0; i < v.length; i += 2) {
    out.add(int.parse(v.substring(i, i + 2), radix: 16));
  }
  return out;
}

/// True when [value] is a `0x`-prefixed hex string of exactly [byteLength]
/// bytes (64 hex chars for a 32-byte key, 128 for a 64-byte signature).
bool isHex(String value, int byteLength) {
  if (!value.startsWith('0x')) return false;
  final String body = value.substring(2);
  if (body.length != byteLength * 2) return false;
  return RegExp(r'^[0-9a-f]+$').hasMatch(body);
}
