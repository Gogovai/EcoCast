/// Robust helpers for reading values returned by Supabase (PostgREST).
///
/// PostgREST serializes `timestamptz` / `date` columns as ISO-8601 strings
/// and numeric columns as JSON numbers, so hard `as DateTime?` / `as int`
/// casts can throw at runtime (e.g. `type 'String' is not a subtype of type
/// 'DateTime?'`). Every repository should read DB rows through these
/// helpers instead of casting directly.
library;

/// Parses a DB timestamp (`DateTime` or ISO-8601 string) into a `DateTime`,
/// or `null` when the value is absent / unparseable.
DateTime? dbDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed;
    // PostgREST can return timestamps like "2026-08-05T12:34:56.789+00:00"
    // (parsed above) or date-only values — tryParse already covers both.
  }
  return null;
}

/// Parses a DB value into an `int`, tolerating `int`, `double` and numeric
/// strings. Returns `fallback` (default 0) when absent / unparseable.
int dbInt(Object? value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

/// Parses a DB value into a `double`. Returns `fallback` when absent.
double dbDouble(Object? value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

/// Parses a DB value into a `bool`, tolerating JSON booleans and strings
/// like `"true"` / `"false"`. Returns `fallback` (default false) otherwise.
bool dbBool(Object? value, {bool fallback = false}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is String) {
    final v = value.toLowerCase();
    if (v == 'true') return true;
    if (v == 'false') return false;
  }
  return fallback;
}
