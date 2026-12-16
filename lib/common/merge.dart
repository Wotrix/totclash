import 'dart:io';

import 'yaml.dart';

/// The starting point offered in the merge editor.
const mergeConfigTemplate =
    '''# Applied to every profile before scripts and overrides.
# Lists and scalar values replace the profile value.
# Maps are merged key by key, except dns (shallow overlay) and hosts (replace).
dns:
  enable: true
  nameserver-policy:
    example.com: 1.1.1.1
hosts: {}
''';

Map<String, dynamic> _lowercaseKeys(Map<dynamic, dynamic> source) => {
  for (final entry in source.entries)
    entry.key.toString().toLowerCase(): entry.value,
};

Object? _deepMerge(Object? base, Object? overlay) {
  if (base is Map && overlay is Map) {
    final result = <String, dynamic>{};
    for (final entry in base.entries) {
      result[entry.key.toString()] = entry.value;
    }
    for (final entry in overlay.entries) {
      final key = entry.key.toString();
      result[key] = result.containsKey(key)
          ? _deepMerge(result[key], entry.value)
          : entry.value;
    }
    return result;
  }
  return overlay;
}

/// Mirrors clash-verge-rev's `use_merge`: keys are lowercased, `dns` receives a
/// shallow overlay, `hosts` is replaced wholesale, and everything else is
/// merged recursively. A null/empty patch returns the config unchanged.
Map<String, dynamic> applyConfigMerge(
  Map<String, dynamic> config,
  Map<String, dynamic> merge,
) {
  final result = Map<String, dynamic>.from(config);
  for (final entry in _lowercaseKeys(merge).entries) {
    final key = entry.key;
    final value = entry.value;
    final existing = result[key];
    if (key == 'dns' &&
        existing is Map &&
        value is Map &&
        result.containsKey(key)) {
      final dns = <String, dynamic>{
        for (final entry in existing.entries) entry.key.toString(): entry.value,
      };
      dns.addAll(_lowercaseKeys(value));
      result[key] = dns;
      continue;
    }
    if (key == 'hosts') {
      result[key] = value;
      continue;
    }
    if (key == 'rules' && value is List && value.isNotEmpty) {
      // A merged rule is meant to take the traffic it names before the
      // profile's own rules reach it, and a profile usually ends in MATCH.
      final existing = result['rules'];
      final profileRules = existing is List
          ? existing.map((rule) => rule.toString()).toList()
          : const <String>[];
      result[key] = [...value.map((rule) => rule.toString()), ...profileRules];
      continue;
    }
    result[key] = result.containsKey(key) ? _deepMerge(existing, value) : value;
  }
  return result;
}

/// Reads the optional global merge file. Malformed files are ignored so a
/// typo in the editor can never stop a profile from loading.
Future<Map<String, dynamic>?> readMergeConfig(String path) async {
  final file = File(path);
  if (!await file.exists()) {
    return null;
  }
  try {
    final loaded = loadPlainYaml(await file.readAsString());
    if (loaded is Map && loaded.isNotEmpty) {
      return _lowercaseKeys(loaded);
    }
  } catch (_) {
    return null;
  }
  return null;
}
