import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:tot_clash/common/file.dart';
import 'package:tot_clash/common/macos_update.dart';
import 'package:tot_clash/common/path.dart';
import 'package:tot_clash/common/print.dart';
import 'package:tot_clash/common/release_asset.dart';
import 'package:tot_clash/common/release_version.dart';
import 'package:tot_clash/common/system.dart';
import 'package:tot_clash/enum/enum.dart';
import 'package:tot_clash/plugins/app.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:path/path.dart';
import 'package:url_launcher/url_launcher.dart';

sealed class UpdateState {
  const UpdateState();
}

final class UpdateIdle extends UpdateState {
  const UpdateIdle();
}

final class UpdateChecking extends UpdateState {
  const UpdateChecking({required this.user});

  final bool user;
}

final class UpdatePrompted extends UpdateState {
  const UpdatePrompted();
}

enum UpdateCheckOutcome {
  settled,

  /// The person asked while an update was downloading or downloaded.
  downloading,
}

sealed class UpdateDownload extends UpdateState {
  const UpdateDownload(this.tag);

  final String tag;
}

final class UpdateDownloading extends UpdateDownload {
  const UpdateDownloading(super.tag, {this.received = 0, this.total = 0});

  final int received;

  /// Zero until the server reports a length.
  final int total;
}

final class UpdateReady extends UpdateDownload {
  const UpdateReady(super.tag, this.path);

  final String path;
}

@visibleForTesting
SelfUpdateAsset? Function() resolveSelfUpdateAsset = () => selfUpdateAssetFor(
  Abi.current(),
  replaceable: system.isWindows
      ? isInstalledWindowsBuild
      : macosAppUpdate?.canReplace ?? false,
);

final MacosAppUpdate? macosAppUpdate = switch (system.isMacOS
    ? appBundleOf(Platform.resolvedExecutable)
    : null) {
  final bundle? => MacosAppUpdate(bundle),
  null => null,
};

Future<String> get macosInstallFailurePath async {
  return join(await appPath.updateDirPath, 'install-failed');
}

SelfUpdateAsset? get selfUpdateAsset => resolveSelfUpdateAsset();

@visibleForTesting
Future<bool> Function(Uri uri) launchReleasePage = launchUrl;

const _builtReleaseTag = String.fromEnvironment('RELEASE_TAG');

/// A prerelease build carries only `X.Y.Z` as its version name, so the tag
/// tool/package.dart writes into env.json is what tells it apart.
ReleaseVersion installedReleaseVersion(
  String packageVersion, {
  String builtTag = _builtReleaseTag,
}) {
  return ReleaseVersion.tryParse(builtTag) ??
      ReleaseVersion.tryParse(packageVersion) ??
      const ReleaseVersion(0, 0, 0);
}

/// About names a prerelease by its tag, which its version name leaves out.
String installedVersionLabel(
  String packageVersion, {
  String builtTag = _builtReleaseTag,
}) => ReleaseVersion.tryParse(builtTag)?.toString() ?? 'v$packageVersion';

/// The installed version as the update card sets it beside a tag without its
/// leading `v`.
String installedVersionName(
  String packageVersion, {
  String builtTag = _builtReleaseTag,
}) => installedVersionLabel(
  packageVersion,
  builtTag: builtTag,
).replaceFirst(RegExp('^v'), '');

/// Both hosts publish the same release shape. Whichever answers the version
/// check also serves the download and the page, so a host that is unreachable
/// from this network never leaves the user with a dead link.
enum ReleaseHost {
  github('api.github.com', 'github.com', 'Wotrix/totclash'),
  cnb('api.cnb.cool', 'cnb.cool', 'NTZ-333/Totclash');

  const ReleaseHost(this.apiHost, this.webHost, this.repository);

  final String apiHost;
  final String webHost;
  final String repository;

  Uri latestReleaseUri() => switch (this) {
    github => Uri.https(apiHost, '/repos/$repository/releases/latest'),
    cnb => Uri.https(apiHost, '/$repository/-/releases/latest'),
  };

  Uri releasesUri({required int page, required int perPage}) => Uri.https(
    apiHost,
    switch (this) {
      github => '/repos/$repository/releases',
      cnb => '/$repository/-/releases',
    },
    {'per_page': '$perPage', 'page': '$page'},
  );

  Uri releasePageUri(String tag) => switch (this) {
    github => Uri.https(webHost, '/$repository/releases/tag/$tag'),
    cnb => Uri.https(webHost, '/$repository/-/releases/tag/$tag'),
  };

  Uri assetUri(String tag, String name) => switch (this) {
    github => Uri.https(webHost, '/$repository/releases/download/$tag/$name'),
    cnb => Uri.https(webHost, '/$repository/-/releases/download/$tag/$name'),
  };
}

/// The host that answered the last check; downloads and pages follow it.
ReleaseHost _activeReleaseHost = ReleaseHost.github;
ReleaseHost get activeReleaseHost => _activeReleaseHost;

/// Kept public so a download started from a cached version check follows the
/// host that answered it.
void setActiveReleaseHost(ReleaseHost host) => _activeReleaseHost = host;

Future<bool> openReleasePage(String tag) {
  return launchReleasePage(activeReleaseHost.releasePageUri(tag));
}

Uri releaseAssetUri(String tag, String name) {
  return activeReleaseHost.assetUri(tag, name);
}

Future<String> fileSha256(String path) {
  return Isolate.run(() async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  });
}

// The installer that relaunched the app may still hold its file open.
Future<void> clearUpdateDownloads() async {
  try {
    await app?.clearDownloads();
    await safeDeletePath(await appPath.updateDirPath);
  } on PlatformException catch (error) {
    commonPrint.log(
      'Clearing system downloads failed: ${compactError(error)}',
      logLevel: LogLevel.warning,
    );
  } on FileSystemException catch (error) {
    commonPrint.log(
      'Clearing update downloads failed: ${compactError(error)}',
      logLevel: LogLevel.warning,
    );
  }
}

// Inno Setup writes unins000.exe beside the app; the portable zip has none.
bool get isInstalledWindowsBuild {
  return File(join(appPath.executableDirPath, 'unins000.exe')).existsSync();
}

// inno_setup.iss waits for `updatefrom` to exit, then relaunches the app.
String windowsUpdateArguments(int pid) {
  return '/SILENT /SUPPRESSMSGBOXES /NORESTART /SP- /updatefrom=$pid';
}
