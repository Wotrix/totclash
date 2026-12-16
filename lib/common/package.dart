import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:tot_clash/common/constant.dart';

extension PackageInfoExtension on PackageInfo {
  /// A subscription server answers a client it does not know with a refusal,
  /// so the name it reads first is a client it serves and the app's own name
  /// follows in parentheses, where it still tells a server log which one asked.
  String get ua =>
      '$subscriptionClientUa ($appName/v$version; ${Platform.operatingSystem})';
}

const releaseNotesBeginMarker = '<!-- totclash:changelog:begin -->';
const releaseNotesEndMarker = '<!-- totclash:changelog:end -->';

List<String> parseReleaseBody(String? body) {
  if (body == null) return [];
  final regex = RegExp(r'^[ \t]*-[ \t]+(.*)$', multiLine: true);
  return regex
      .allMatches(scopeReleaseNotes(body))
      .map((match) => match.group(1)?.trim() ?? '')
      .where((item) => item.isNotEmpty)
      .toList();
}

String scopeReleaseNotes(String body) {
  final begin = body.indexOf(releaseNotesBeginMarker);
  if (begin < 0) return body;
  final start = begin + releaseNotesBeginMarker.length;
  final end = body.indexOf(releaseNotesEndMarker, start);
  return end < 0 ? body.substring(start) : body.substring(start, end);
}
