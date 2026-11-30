import 'flag_codes.dart';

/// The regional-indicator pair a two-letter code spells, for the flag set that
/// ships as images: a code without one still shows as its own letters.
extension CountryFlagEmoji on String {
  String get countryFlagEmoji {
    final code = toUpperCase();
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(code)) {
      return this;
    }
    const regionalIndicatorA = 0x1F1E6;
    return String.fromCharCodes([
      code.codeUnitAt(0) - 0x41 + regionalIndicatorA,
      code.codeUnitAt(1) - 0x41 + regionalIndicatorA,
    ]);
  }
}

const _namedCountries = <(String keyword, String code)>[
  ('中国香港', 'HK'),
  ('香港', 'HK'),
  ('中国台湾', 'TW'),
  ('台湾', 'TW'),
  ('中国澳门', 'MO'),
  ('澳门', 'MO'),
  ('美国', 'US'),
  ('日本', 'JP'),
  ('新加坡', 'SG'),
  ('英国', 'GB'),
  ('德国', 'DE'),
  ('法国', 'FR'),
  ('韩国', 'KR'),
  ('加拿大', 'CA'),
  ('澳大利亚', 'AU'),
  ('俄罗斯', 'RU'),
  ('印度', 'IN'),
  ('印尼', 'ID'),
  ('泰国', 'TH'),
  ('越南', 'VN'),
  ('马来西亚', 'MY'),
  ('菲律宾', 'PH'),
  ('土耳其', 'TR'),
  ('巴西', 'BR'),
  ('中国', 'CN'),
];

/// Best-effort country code for a proxy name such as `US-01` or `日本 01`.
/// Returns null when nothing recognizable is present, so callers can keep
/// showing the real geo result from the Core.
String? countryCodeFromName(String name) {
  if (name.isEmpty) return null;
  final upper = name.toUpperCase();
  final match = RegExp(r'\b([A-Z]{2})[-\s_]?\d+\b').firstMatch(upper);
  if (match != null) {
    final code = match.group(1)!;
    if (availableFlagCodes.contains(code)) return code;
  }
  final bare = RegExp(r'^[A-Z]{2}$').hasMatch(upper) ? upper : null;
  if (bare != null && availableFlagCodes.contains(bare)) return bare;
  for (final entry in _namedCountries) {
    if (name.contains(entry.$1)) return entry.$2;
  }
  return null;
}
