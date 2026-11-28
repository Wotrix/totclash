import 'package:tot_clash/common/network_acceleration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'hosts mode writes one rule per unique domain with the chosen target',
    () {
      final rules = accelerationRules([
        'steam.store',
        'steam.community',
        'epic.store',
      ], target: '节点组');
      expect(rules, contains('DOMAIN-SUFFIX,store.steampowered.com,节点组'));
      expect(rules, contains('DOMAIN-SUFFIX,epicgames.com,节点组'));
      expect(rules.length, 4);
    },
  );

  test('a rule only takes over the rows that are on', () {
    final steam = accelerationPresetById('steam')!;
    final rules = accelerationRules(['steam.store']);
    expect(rules, contains('DOMAIN-SUFFIX,store.steampowered.com,PROXY'));
    expect(rules, isNot(contains('DOMAIN-SUFFIX,steamcommunity.com,PROXY')));
    expect(enabledServicesOf(steam, {'steam.store'}).length, 1);
    expect(enabledServicesOf(steam, {'steam.store'}).single.label, 'Steam 商店');
  });

  test('reads enabled rows and target back from a merge config', () {
    final state = accelerationStateFrom({
      'rules': accelerationRules(['steam.store'], target: 'PROXY'),
    });
    expect(state.enabledIds, contains('steam.store'));
    expect(state.enabledIds, isNot(contains('steam.community')));
    expect(state.enabledIds, isNot(contains('epic.store')));
    expect(state.target, 'PROXY');
    expect(state.mode, AccelerationMode.hosts);
  });

  test('pac mode takes over the whole app, one rule per executable', () {
    final rules = accelerationRules([
      'steam.store',
    ], mode: AccelerationMode.pac);
    expect(rules, contains('PROCESS-NAME,steam.exe,PROXY'));
    expect(rules, contains('PROCESS-NAME,steamwebhelper.exe,PROXY'));
    expect(rules.every((rule) => rule.startsWith('PROCESS-NAME,')), isTrue);
  });

  test('DNS intercept writes exact DOMAIN rules', () {
    final rules = accelerationRules(
      ['github.huggingface'],
      mode: AccelerationMode.dnsIntercept,
      target: '游戏',
    );
    expect(rules, ['DOMAIN,huggingface.co,游戏']);
    expect(
      accelerationStateFrom({'rules': rules}).mode,
      AccelerationMode.dnsIntercept,
    );
  });

  test('system mode writes a single MATCH rule and reads back as all on', () {
    final rules = accelerationRules(
      ['steam.store'],
      mode: AccelerationMode.system,
      target: '节点组',
    );
    expect(rules, ['MATCH,节点组']);
    final state = accelerationStateFrom({'rules': rules});
    expect(state.mode, AccelerationMode.system);
    expect(state.target, '节点组');
    expect(state.enabledIds.length, accelerationServices.length);
  });

  test('an empty selection writes no rule', () {
    expect(accelerationRules(const []), isEmpty);
    expect(accelerationStateFrom({'rules': <String>[]}).enabledIds, isEmpty);
    expect(accelerationStateFrom({}).enabledIds, isEmpty);
  });

  test('every preset names a brand mark and probeable rows', () {
    for (final preset in accelerationPresets) {
      expect(preset.brand, isNotEmpty, reason: preset.id);
      expect(preset.services, isNotEmpty, reason: preset.id);
      expect(preset.domains, isNotEmpty, reason: preset.id);
      expect(preset.isLeaf, preset.services.length == 1, reason: preset.id);
      for (final service in preset.services) {
        expect(service.domains, isNotEmpty, reason: service.id);
        expect(
          service.probeAddress,
          startsWith('https://'),
          reason: service.id,
        );
      }
    }
    expect(
      accelerationPresets.map((preset) => preset.id).toSet().length,
      accelerationPresets.length,
    );
    expect(
      accelerationServices.map((service) => service.id).toSet().length,
      accelerationServices.length,
    );
  });

  test('carries the platform list and services shown by SteamTools', () {
    final ids = accelerationPlatformPresets.map((preset) => preset.id).toList();
    for (final id in [
      'steam',
      'twitch',
      'origin',
      'uplay',
      'xiaomi',
      'google',
      'spotify',
      'microsoft',
      'github',
      'roblox',
      'modio',
      'nexusmods',
      'netease',
      'vipshop',
    ]) {
      expect(ids, contains(id), reason: id);
    }
    final steam = accelerationPresetById('steam')!;
    expect(
      steam.services.map((service) => service.label),
      containsAll([
        'Steam 图片',
        'Steam 静态资源',
        'Steam 更新',
        'Steam 社区',
        'Steam 商店',
        'Steam 社区视频封面加载',
      ]),
    );
    expect(accelerationServiceById('steam.cover')!.beta, isTrue);
    expect(accelerationServiceById('github.huggingface')!.beta, isTrue);
    expect(accelerationServiceById('steam.community')!.expandable, isTrue);
  });

  test('game presets are gone', () {
    expect(accelerationPresetsOf(AccelerationCategory.game), isEmpty);
    for (final id in ['lol', 'valorant', 'gta']) {
      expect(accelerationPresetById(id), isNull, reason: id);
    }
  });
}
