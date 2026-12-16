import 'dart:io';

import 'package:collection/collection.dart';

import 'file.dart';
import 'merge.dart';
import 'path.dart';
import 'yaml.dart';

/// Which tab of the acceleration page a preset belongs to.
enum AccelerationCategory { platform, game }

/// How the rules for the enabled services are written into `merge.yaml`.
enum AccelerationMode {
  /// `DOMAIN-SUFFIX` rules: the host and all its subdomains go to the group.
  hosts('DOMAIN-SUFFIX'),

  /// `DOMAIN` rules: only the exact host goes to the group.
  dnsIntercept('DOMAIN'),

  /// `PROCESS-NAME` rules: the whole app is taken over.
  pac('PROCESS-NAME'),

  /// `MATCH`: every request goes through the group.
  system('MATCH');

  const AccelerationMode(this.ruleType);

  final String ruleType;

  static AccelerationMode? byRuleType(String ruleType) {
    for (final mode in values) {
      if (mode.ruleType == ruleType) return mode;
    }
    return null;
  }
}

/// One row under a preset: the part of a platform a rule can be turned on for.
class AccelerationService {
  const AccelerationService({
    required this.id,
    required this.label,
    required this.domains,
    this.beta = false,
    this.probeHost,
    this.subdomains = const [],
  });

  final String id;
  final String label;
  final List<String> domains;

  /// Shown next to the name in the check list.
  final bool beta;

  /// The host used for the latency probe. Defaults to the first domain.
  final String? probeHost;

  /// Domains revealed when the row's chevron is opened in the check tab.
  final List<String> subdomains;

  bool get expandable => subdomains.isNotEmpty;

  String get probeAddress => 'https://${probeHost ?? domains.first}';
}

class AccelerationPreset {
  const AccelerationPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.brand,
    required this.color,
    required this.category,
    required this.services,
    this.processes = const [],
  });

  final String id;
  final String label;
  final String description;

  /// File name, without extension, of the brand mark in `assets/images/brands`.
  final String brand;

  /// The mark's tile fill, `0xRRGGBB`.
  final int color;
  final AccelerationCategory category;
  final List<AccelerationService> services;

  /// Executables the process rules take over, one rule each.
  final List<String> processes;

  List<String> get domains => [
    for (final service in services) ...service.domains,
  ];

  /// A preset with one service draws as a row of its own, without children.
  bool get isLeaf => services.length == 1;
}

/// The platform list follows SteamTools' accelerate project groups: the group
/// names and the Steam / Twitch / GitHub sub-services come straight from its
/// `AccelerateProjectGroupDTO` definitions.
const accelerationPlatformPresets = <AccelerationPreset>[
  AccelerationPreset(
    id: 'steam',
    label: 'Steam 服务',
    description: '商店、社区与下载',
    brand: 'steam',
    color: 0x1B2838,
    category: AccelerationCategory.platform,
    processes: ['steam.exe', 'steamwebhelper.exe'],
    services: [
      AccelerationService(
        id: 'steam.images',
        label: 'Steam 图片',
        domains: [
          'steamcdn-a.akamaihd.net',
          'steamuserimages-a.akamaihd.net',
          'cdn.akamai.steamstatic.com',
        ],
      ),
      AccelerationService(
        id: 'steam.static',
        label: 'Steam 静态资源',
        domains: ['steamstatic.com', 'community.steamstatic.com'],
      ),
      AccelerationService(
        id: 'steam.update',
        label: 'Steam 更新',
        domains: ['media.steampowered.com'],
      ),
      AccelerationService(
        id: 'steam.community',
        label: 'Steam 社区',
        domains: ['steamcommunity.com'],
        subdomains: ['www.steamcommunity.com', 'steamcommunity.com'],
      ),
      AccelerationService(
        id: 'steam.store',
        label: 'Steam 商店',
        domains: ['store.steampowered.com', 'api.steampowered.com'],
        subdomains: ['store.steampowered.com', 'api.steampowered.com'],
      ),
      AccelerationService(
        id: 'steam.cover',
        label: 'Steam 社区视频封面加载',
        domains: [
          'video.akamai.steamstatic.com',
          'video.fastly.steamstatic.com',
        ],
        beta: true,
      ),
      AccelerationService(
        id: 'steam.chat',
        label: 'Steam 好友聊天',
        domains: ['steam-chat.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'twitch',
    label: 'Twitch 直播',
    description: '直播、聊天与掉宝',
    brand: 'twitch',
    color: 0x9146FF,
    category: AccelerationCategory.platform,
    processes: ['Twitch.exe'],
    services: [
      AccelerationService(
        id: 'twitch.chat',
        label: 'Twitch 直播聊天',
        domains: ['irc-ws.chat.twitch.tv'],
        subdomains: ['irc-ws.chat.twitch.tv', 'irc-ws-r.chat.twitch.tv'],
      ),
      AccelerationService(
        id: 'twitch.login',
        label: 'Twitch 登录',
        domains: ['passport.twitch.tv'],
      ),
      AccelerationService(
        id: 'twitch.thirdparty',
        label: 'Twitch 第三方关联登录',
        domains: ['id.twitch.tv'],
      ),
      AccelerationService(
        id: 'twitch.drops',
        label: 'Twitch 直播掉宝服务',
        domains: ['countess.twitch.tv', 'pubsub-edge.twitch.tv'],
        subdomains: [
          'countess.twitch.tv',
          'video-edge-d6c541.pdx01.abs.hls.ttvnw.net',
          'pubsub-edge.twitch.tv',
        ],
      ),
      AccelerationService(
        id: 'twitch.site',
        label: 'Twitch 直播网页加载',
        domains: ['twitch.tv'],
        subdomains: ['www.twitch.tv', 'gql.twitch.tv', 'api.twitch.tv'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'origin',
    label: 'Origin',
    description: 'EA 老版启动器',
    brand: 'origin',
    color: 0xF56C2D,
    category: AccelerationCategory.platform,
    processes: ['Origin.exe'],
    services: [
      AccelerationService(
        id: 'origin.download',
        label: 'Origin 游戏下载',
        domains: ['origin-a.akamaihd.net'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'uplay',
    label: 'Uplay',
    description: 'Ubisoft Connect 更新',
    brand: 'ubisoft',
    color: 0x0F7BC4,
    category: AccelerationCategory.platform,
    processes: ['UbisoftConnect.exe', 'upc.exe'],
    services: [
      AccelerationService(
        id: 'uplay.update',
        label: 'Uplay 更新',
        domains: ['static3.cdn.ubi.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'xiaomi',
    label: '小米 CDN',
    description: '小米游戏与下载资源',
    brand: 'xiaomi',
    color: 0xFF6900,
    category: AccelerationCategory.platform,
    services: [
      AccelerationService(
        id: 'xiaomi.cdn',
        label: '小米 CDN',
        domains: ['cdn.miwifi.com', 'cdn.cnbj1.fds.api.mi-img.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'google',
    label: 'Google 服务',
    description: '验证码与登录',
    brand: 'google',
    color: 0x4285F4,
    category: AccelerationCategory.platform,
    services: [
      AccelerationService(
        id: 'google.recaptcha',
        label: 'Google 验证码',
        domains: ['www.google.com'],
        subdomains: ['www.google.com', 'www.recaptcha.net'],
      ),
      AccelerationService(
        id: 'google.account',
        label: 'Google 账号',
        domains: ['accounts.google.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'spotify',
    label: 'Spotify',
    description: '音乐与播客',
    brand: 'spotify',
    color: 0x1DB954,
    category: AccelerationCategory.platform,
    processes: ['Spotify.exe'],
    services: [
      AccelerationService(
        id: 'spotify.client',
        label: 'Spotify 客户端',
        domains: ['spotify.com'],
      ),
      AccelerationService(
        id: 'spotify.cdn',
        label: 'Spotify 音乐资源',
        domains: ['scdn.co'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'microsoft',
    label: '微软商店平台',
    description: 'Microsoft Store 与账号',
    brand: 'microsoftstore',
    color: 0x0078D4,
    category: AccelerationCategory.platform,
    processes: ['GameBar.exe'],
    services: [
      AccelerationService(
        id: 'microsoft.store',
        label: 'Microsoft Store',
        domains: ['store.microsoft.com', 'microsoft.com'],
        subdomains: [
          'store.microsoft.com',
          'www.microsoft.com',
          'login.live.com',
        ],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'github',
    label: 'GitHub',
    description: '代码、Raw 与 Pages',
    brand: 'github',
    color: 0x24292F,
    category: AccelerationCategory.platform,
    processes: ['GitHubDesktop.exe'],
    services: [
      AccelerationService(
        id: 'github.huggingface',
        label: 'huggingface.co',
        domains: ['huggingface.co'],
        beta: true,
      ),
      AccelerationService(
        id: 'github.pages',
        label: 'GitHub Pages',
        domains: ['github.io'],
      ),
      AccelerationService(
        id: 'github.raw',
        label: 'GitHub Raw（图片加载）',
        domains: [
          'githubusercontent.com',
          'raw.githubusercontent.com',
          'avatars.githubusercontent.com',
          'user-images.githubusercontent.com',
        ],
        subdomains: [
          'raw.githubusercontent.com',
          'avatars.githubusercontent.com',
          'user-images.githubusercontent.com',
        ],
      ),
      AccelerationService(
        id: 'github.gist',
        label: 'GitHub Gist',
        domains: ['gist.github.com'],
      ),
      AccelerationService(
        id: 'github.site',
        label: 'GitHub 网站',
        domains: ['github.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'roblox',
    label: 'Roblox',
    description: '客户端与资源',
    brand: 'roblox',
    color: 0xE2232F,
    category: AccelerationCategory.platform,
    processes: ['RobloxPlayerBeta.exe'],
    services: [
      AccelerationService(
        id: 'roblox.site',
        label: 'Roblox 网站',
        domains: ['roblox.com'],
      ),
      AccelerationService(
        id: 'roblox.cdn',
        label: 'Roblox 资源',
        domains: ['rbxcdn.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'modio',
    label: 'Mod.io',
    description: '游戏模组平台',
    brand: 'modio',
    color: 0x00A9A5,
    category: AccelerationCategory.platform,
    services: [
      AccelerationService(
        id: 'modio.site',
        label: 'Mod.io',
        domains: ['mod.io'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'nexusmods',
    label: 'Nexus Mods',
    description: '模组下载与图片',
    brand: 'nexusmods',
    color: 0x87CEEB,
    category: AccelerationCategory.platform,
    services: [
      AccelerationService(
        id: 'nexusmods.site',
        label: 'Nexus Mods',
        domains: ['nexusmods.com'],
      ),
      AccelerationService(
        id: 'nexusmods.images',
        label: 'Nexus Mods 图片',
        domains: ['images.nexusmods.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'netease',
    label: '网易服务',
    description: '网易游戏与账号',
    brand: 'neteasecloudmusic',
    color: 0xE60012,
    category: AccelerationCategory.platform,
    services: [
      AccelerationService(
        id: 'netease.game',
        label: '网易游戏',
        domains: ['netease.com'],
      ),
      AccelerationService(
        id: 'netease.mail',
        label: '网易邮箱',
        domains: ['163.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'vipshop',
    label: '唯品会',
    description: '唯品会购物',
    brand: 'vipshop',
    color: 0xE4002E,
    category: AccelerationCategory.platform,
    services: [
      AccelerationService(
        id: 'vipshop.site',
        label: '唯品会',
        domains: ['vip.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'epic',
    label: 'Epic Games',
    description: '商店与启动器',
    brand: 'epicgames',
    color: 0x2A2A2A,
    category: AccelerationCategory.platform,
    processes: ['EpicGamesLauncher.exe'],
    services: [
      AccelerationService(
        id: 'epic.store',
        label: 'Epic 商店',
        domains: ['epicgames.com'],
      ),
      AccelerationService(
        id: 'epic.cdn',
        label: 'Epic CDN',
        domains: ['epicgamescdn.com'],
      ),
      AccelerationService(
        id: 'epic.ue',
        label: '虚幻引擎',
        domains: ['unrealengine.com'],
      ),
      AccelerationService(
        id: 'epic.esports',
        label: 'Epic 电竞',
        domains: ['epicsports.gg'],
        beta: true,
      ),
    ],
  ),
  AccelerationPreset(
    id: 'battlenet',
    label: 'Battle.net',
    description: '暴雪战网与下载',
    brand: 'battledotnet',
    color: 0x148EFF,
    category: AccelerationCategory.platform,
    processes: ['Battle.net.exe', 'Agent.exe'],
    services: [
      AccelerationService(
        id: 'battlenet.client',
        label: '战网客户端',
        domains: ['battle.net'],
      ),
      AccelerationService(
        id: 'battlenet.site',
        label: '暴雪官网',
        domains: ['blizzard.com'],
      ),
      AccelerationService(
        id: 'battlenet.cdn',
        label: '游戏下载',
        domains: ['blizzardcdn.net'],
      ),
      AccelerationService(
        id: 'battlenet.wow',
        label: '魔兽世界',
        domains: ['worldofwarcraft.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'ea',
    label: 'EA app',
    description: 'EA 与 Origin',
    brand: 'ea',
    color: 0xF56C2D,
    category: AccelerationCategory.platform,
    processes: ['EADesktop.exe', 'Origin.exe'],
    services: [
      AccelerationService(id: 'ea.store', label: 'EA 商店', domains: ['ea.com']),
      AccelerationService(
        id: 'ea.origin',
        label: 'Origin 客户端',
        domains: ['origin.com'],
      ),
      AccelerationService(
        id: 'ea.assets',
        label: 'EA 资源',
        domains: ['eaassets.com', 'eacdn.net'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'riot',
    label: 'Riot Games',
    description: '拳头客户端与更新',
    brand: 'riotgames',
    color: 0xD32936,
    category: AccelerationCategory.platform,
    processes: ['RiotClientServices.exe'],
    services: [
      AccelerationService(
        id: 'riot.client',
        label: 'Riot 客户端',
        domains: ['riotgames.com'],
      ),
      AccelerationService(
        id: 'riot.lol',
        label: '英雄联盟',
        domains: ['leagueoflegends.com'],
      ),
      AccelerationService(
        id: 'riot.cdn',
        label: 'Riot CDN',
        domains: ['riotcdn.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'gog',
    label: 'GOG',
    description: 'GOG 商店与 Galaxy',
    brand: 'gogdotcom',
    color: 0x86328A,
    category: AccelerationCategory.platform,
    processes: ['GalaxyClient.exe'],
    services: [
      AccelerationService(
        id: 'gog.store',
        label: 'GOG 游戏平台',
        domains: ['gog.com'],
        subdomains: ['www.gog.com', 'cdn.gog.com', 'api.gog.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'ubisoft',
    label: 'Ubisoft',
    description: 'Ubisoft Connect',
    brand: 'ubisoft',
    color: 0x0F7BC4,
    category: AccelerationCategory.platform,
    processes: ['UbisoftConnect.exe', 'upc.exe'],
    services: [
      AccelerationService(
        id: 'ubisoft.connect',
        label: 'Ubisoft Connect',
        domains: ['ubisoftconnect.com'],
      ),
      AccelerationService(
        id: 'ubisoft.site',
        label: '育碧官网',
        domains: ['ubisoft.com'],
      ),
    ],
  ),
  AccelerationPreset(
    id: 'discord',
    label: 'Discord',
    description: '客户端与语音',
    brand: 'discord',
    color: 0x5865F2,
    category: AccelerationCategory.platform,
    processes: ['Discord.exe'],
    services: [
      AccelerationService(
        id: 'discord.app',
        label: 'Discord 客户端',
        domains: ['discord.com'],
      ),
      AccelerationService(
        id: 'discord.voice',
        label: 'Discord 语音',
        domains: ['discordapp.com'],
      ),
      AccelerationService(
        id: 'discord.images',
        label: 'Discord 图片加载',
        domains: ['discordapp.net'],
      ),
      AccelerationService(
        id: 'discord.invite',
        label: '邀请链接',
        domains: ['discord.gg'],
      ),
    ],
  ),
];

/// Every preset, platforms first.
const accelerationPresets = <AccelerationPreset>[
  ...accelerationPlatformPresets,
];

/// Every row a rule can be turned on for, platforms first.
final accelerationServices = <AccelerationService>[
  for (final preset in accelerationPresets) ...preset.services,
];

const defaultAccelerationTarget = 'PROXY';

/// A rule whose target group is missing makes the Core reject the whole rule
/// list, so a saved name that the current profile no longer offers falls back
/// to the first group it does.
String resolveAccelerationTarget(String target, Iterable<String> groups) {
  final name = target.trim();
  final available = [
    for (final group in groups)
      if (group.trim().isNotEmpty) group.trim(),
  ];
  if (available.isEmpty) {
    return name.isEmpty ? defaultAccelerationTarget : name;
  }
  if (name.isNotEmpty && available.contains(name)) return name;
  return available.first;
}

List<AccelerationPreset> accelerationPresetsOf(AccelerationCategory category) =>
    switch (category) {
      AccelerationCategory.platform => accelerationPlatformPresets,
      AccelerationCategory.game => const <AccelerationPreset>[],
    };

AccelerationPreset? accelerationPresetById(String id) =>
    accelerationPresets.firstWhereOrNull((preset) => preset.id == id);

AccelerationService? accelerationServiceById(String id) =>
    accelerationServices.firstWhereOrNull((service) => service.id == id);

/// The rows of [preset] that [enabledIds] holds.
List<AccelerationService> enabledServicesOf(
  AccelerationPreset preset,
  Set<String> enabledIds,
) => [
  for (final service in preset.services)
    if (enabledIds.contains(service.id)) service,
];

/// One rule per unique target, sorted so a rewrite of the same selection is
/// byte-identical.
///
/// A domain rule takes over one row; a process rule takes over the whole app,
/// so any enabled row of a preset brings all of its executables in.
List<String> accelerationRules(
  Iterable<String> enabledIds, {
  String target = defaultAccelerationTarget,
  AccelerationMode mode = AccelerationMode.hosts,
}) {
  final ids = enabledIds.toSet();
  final targets = <String>{};
  for (final preset in accelerationPresets) {
    final enabled = enabledServicesOf(preset, ids);
    if (enabled.isEmpty) continue;
    switch (mode) {
      case AccelerationMode.hosts:
      case AccelerationMode.dnsIntercept:
        for (final service in enabled) {
          targets.addAll(service.domains);
        }
      case AccelerationMode.pac:
        targets.addAll(preset.processes);
      case AccelerationMode.system:
        targets.add('');
    }
  }
  if (mode == AccelerationMode.system) {
    return ['MATCH,$target'];
  }
  final sorted = targets.toList()..sort();
  return [for (final value in sorted) '${mode.ruleType},$value,$target'];
}

/// What the merge file currently holds: the enabled rows, the group the rules
/// point at, how the rules are written, and since when they have been on.
typedef AccelerationState = ({
  Set<String> enabledIds,
  String target,
  AccelerationMode mode,
  DateTime? appliedAt,
});

const emptyAccelerationState = (
  enabledIds: <String>{},
  target: defaultAccelerationTarget,
  mode: AccelerationMode.hosts,
  appliedAt: null,
);

AccelerationState accelerationStateFrom(
  Map<String, dynamic> mergeConfig, {
  DateTime? appliedAt,
}) {
  final rules = mergeConfig['rules'];
  if (rules is! List || rules.isEmpty) {
    return emptyAccelerationState;
  }
  final texts = rules.whereType<String>().toList();
  var target = defaultAccelerationTarget;
  var mode = AccelerationMode.hosts;
  final first = texts.firstOrNull?.split(',');
  if (first != null) {
    mode = AccelerationMode.byRuleType(first[0].trim()) ?? mode;
    if (first.length >= 3) {
      target = first[2].trim();
    } else if (first.length >= 2 && mode == AccelerationMode.system) {
      target = first[1].trim();
    }
  }
  if (mode == AccelerationMode.system) {
    return (
      enabledIds: accelerationServices.map((service) => service.id).toSet(),
      target: target,
      mode: mode,
      appliedAt: appliedAt,
    );
  }
  final values = <String>{
    for (final rule in texts)
      if (rule.split(',').length >= 2 && !rule.startsWith('MATCH,'))
        rule.split(',')[1].trim(),
  };
  final enabled = <String>{};
  for (final preset in accelerationPresets) {
    // A process rule covers the whole app; a domain rule only its own row.
    if (preset.processes.any(values.contains)) {
      enabled.addAll(preset.services.map((service) => service.id));
      continue;
    }
    for (final service in preset.services) {
      if (service.domains.any(values.contains)) {
        enabled.add(service.id);
      }
    }
  }
  return (
    enabledIds: enabled,
    target: target,
    mode: mode,
    appliedAt: enabled.isEmpty ? null : appliedAt,
  );
}

Future<AccelerationState> readAccelerationState() async {
  final path = await appPath.mergeConfigPath;
  final merge = await readMergeConfig(path);
  if (merge == null) {
    return emptyAccelerationState;
  }
  final file = File(path);
  final modified = await file.exists() ? (await file.stat()).modified : null;
  return accelerationStateFrom(merge, appliedAt: modified);
}

/// Rewrites only the `rules` key of the global merge file, preserving dns,
/// hosts and everything else the user has put there.
Future<void> saveAccelerationRules(
  Iterable<String> enabledIds, {
  String target = defaultAccelerationTarget,
  AccelerationMode mode = AccelerationMode.hosts,
}) async {
  final path = await appPath.mergeConfigPath;
  final merge = await readMergeConfig(path) ?? <String, dynamic>{};
  merge['rules'] = accelerationRules(enabledIds, target: target, mode: mode);
  await File(path).writeAsStringAtomically(yaml.encode(merge));
}
