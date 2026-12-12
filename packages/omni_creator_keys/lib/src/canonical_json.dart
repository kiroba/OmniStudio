import 'dart:convert';

/// Canonical JSON: sorted keys, no whitespace.
///
/// Byte-identical to Python's
/// `json.dumps(payload, sort_keys=True, separators=(',', ':'))` for the
/// payloads this package signs (strings, ints, bools, null, lists, maps).
/// Two notes on the match:
/// - Python escapes non-ASCII by default; Dart does not. Signed payloads
///   therefore restrict free text to ASCII (handles are validated to
///   `[a-z0-9._-]`; reasons likewise). Non-ASCII in a signed payload is a
///   bug, not a feature.
/// - Doubles are refused: a signed payload must not depend on float
///   formatting. Timestamps are ISO-8601 strings, never numbers.

/// Encodes [value] as canonical JSON. [value] must be null, bool, int,
/// String, List, or Map with String keys. Throws [ArgumentError]
/// otherwise.
String canonicalJson(Object? value) {
  final StringBuffer out = StringBuffer();
  _write(value, out);
  return out.toString();
}

void _write(Object? value, StringBuffer out) {
  if (value == null) {
    out.write('null');
  } else if (value is bool) {
    out.write(value ? 'true' : 'false');
  } else if (value is int) {
    out.write(value.toString());
  } else if (value is String) {
    out.write(jsonEncode(value));
  } else if (value is List) {
    out.write('[');
    for (int i = 0; i < value.length; i++) {
      if (i > 0) out.write(',');
      _write(value[i], out);
    }
    out.write(']');
  } else if (value is Map) {
    final List<String> keys =
        value.keys.map((Object? k) => k.toString()).toList()..sort();
    out.write('{');
    for (int i = 0; i < keys.length; i++) {
      if (i > 0) out.write(',');
      out.write(jsonEncode(keys[i]));
      out.write(':');
      _write(value[keys[i]], out);
    }
    out.write('}');
  } else {
    throw ArgumentError(
      'canonicalJson cannot encode ${value.runtimeType} (only null, bool, '
      'int, String, List, Map).',
    );
  }
}
