import 'package:tot_clash/common/merge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('merge lowercases patch keys and merges maps deeply', () {
    final result = applyConfigMerge(
      {
        'tun': {'enable': false, 'mtu': 1500},
      },
      {
        'TUN': {'enable': true},
      },
    );
    expect(result['tun'], {'enable': true, 'mtu': 1500});
  });

  test('dns is a shallow overlay and hosts is replaced', () {
    final result = applyConfigMerge(
      {
        'dns': {
          'nameserver': ['9.9.9.9'],
          'fallback-filter': {
            'geoip': true,
            'domain': ['old.example'],
          },
        },
        'hosts': {'old.example': '192.0.2.1'},
      },
      {
        'dns': {
          'fallback-filter': {'geoip': false},
        },
        'hosts': {'new.example': '192.0.2.2'},
      },
    );
    final dns = result['dns'] as Map;
    expect(dns['nameserver'], ['9.9.9.9']);
    expect(dns['fallback-filter'], {'geoip': false});
    expect(result['hosts'], {'new.example': '192.0.2.2'});
  });

  test('lists and scalars replace the profile value, rules go first', () {
    final result = applyConfigMerge(
      {
        'rules': ['a'],
        'mode': 'rule',
      },
      {
        'rules': ['b'],
        'mode': 'direct',
      },
    );
    expect(result['rules'], ['b', 'a']);
    expect(result['mode'], 'direct');
  });
}
