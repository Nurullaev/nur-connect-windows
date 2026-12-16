import 'package:fl_clash/common/nur_connect_servers.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:test/test.dart';

const _nl = Proxy(name: 'Netherlands', type: 'vless');
const _fr = Proxy(name: 'France', type: 'vless');

Group _global(List<Proxy> all, {String now = 'DIRECT'}) =>
    Group(name: 'GLOBAL', type: GroupType.Selector, now: now, all: all);

const _direct = Proxy(name: 'DIRECT', type: 'Direct');
const _reject = Proxy(name: 'REJECT', type: 'Reject');
const _servers = Proxy(name: 'Servers', type: 'Selector');
const _auto = Proxy(name: 'Auto', type: 'URLTest');

void main() {
  group('defaultGlobalTarget', () {
    test('follows the first subscription selector to its server', () {
      final groups = [
        _global([_direct, _reject, _servers, _nl, _fr]),
        const Group(
          name: 'Servers',
          type: GroupType.Selector,
          now: 'Netherlands',
          all: [_nl, _fr],
        ),
      ];
      expect(defaultGlobalTarget(groups), 'Netherlands');
    });

    test('keeps an automatic group as the target', () {
      final groups = [
        _global([_direct, _auto, _nl]),
        const Group(
          name: 'Auto',
          type: GroupType.URLTest,
          now: 'Netherlands',
          all: [_nl],
        ),
      ];
      expect(defaultGlobalTarget(groups), 'Auto');
    });

    test('prefers the group the panel names', () {
      final groups = [
        _global([_direct, _servers, _auto, _nl, _fr]),
        const Group(
          name: 'Servers',
          type: GroupType.Selector,
          now: 'Netherlands',
          all: [_nl, _fr],
        ),
        const Group(
          name: 'Auto',
          type: GroupType.URLTest,
          now: 'France',
          all: [_fr],
        ),
      ];
      expect(defaultGlobalTarget(groups, 'Auto'), 'Auto');
      expect(defaultGlobalTarget(groups, 'Missing'), 'Netherlands');
    });

    test('takes the first server without groups and nothing without one', () {
      expect(
        defaultGlobalTarget([
          _global([_direct, _reject, _fr, _nl]),
        ]),
        'France',
      );
      expect(
        defaultGlobalTarget([
          _global([_direct, _reject]),
        ]),
        isNull,
      );
      expect(defaultGlobalTarget(const []), isNull);
    });
  });

  group('nurConnectServerChoices', () {
    const servers = Group(
      name: 'Servers',
      type: GroupType.Selector,
      now: 'Netherlands',
      all: [_nl, _fr],
    );
    const auto = Group(
      name: 'Auto',
      type: GroupType.URLTest,
      now: 'Netherlands',
      all: [_nl],
    );

    test('GLOBAL lists servers without its selector groups', () {
      final global = _global([_direct, _reject, _servers, _auto, _nl, _fr]);
      final names = nurConnectServerChoices(global, [
        global,
        servers,
        auto,
      ]).map((proxy) => proxy.name);
      expect(names, ['Auto', 'Netherlands', 'France']);
    });

    test('a hidden selector is left out as well', () {
      final global = _global([_servers, _nl]);
      final names = nurConnectServerChoices(global, [
        global,
        servers.copyWith(hidden: true),
      ]).map((proxy) => proxy.name);
      expect(names, ['Netherlands']);
    });

    test('a subscription group keeps every member but built-ins', () {
      const panel = Group(
        name: 'Panel',
        type: GroupType.Selector,
        now: 'Servers',
        all: [_direct, _servers, _nl],
      );
      final names = nurConnectServerChoices(panel, [
        panel,
        servers,
      ]).map((proxy) => proxy.name);
      expect(names, ['Servers', 'Netherlands']);
    });
  });

  group('nurTrayServers', () {
    const autoEu = Proxy(name: 'Auto EU', type: 'URLTest');
    const poland = Proxy(name: 'Poland', type: 'Selector');
    const vpn = Group(
      name: 'VPN',
      type: GroupType.Selector,
      now: 'Auto EU',
      all: [autoEu, _direct, poland, _nl, _nl, _reject, _fr],
    );
    const all = [
      vpn,
      Group(name: 'Auto EU', type: GroupType.URLTest, all: [_nl, _fr]),
      Group(name: 'Poland', type: GroupType.Selector, all: [_nl]),
    ];

    test('splits automatic choices from servers, once each, without '
        'builtin outbounds', () {
      final servers = nurTrayServers(sorted: all, all: all)!;
      expect(servers.group.name, 'VPN');
      expect(servers.automatic.map((p) => p.name), ['Auto EU']);
      expect(servers.servers.map((p) => p.name), [
        'Poland',
        'Netherlands',
        'France',
      ]);
      // Auto EU and Poland are choices already, so no group is left apart.
      expect(servers.others, isEmpty);
    });

    test('follows the group the app shows and keeps unrelated groups', () {
      const media = Group(name: 'Media', type: GroupType.Selector, all: [_fr]);
      final servers = nurTrayServers(
        sorted: [...all, media],
        all: [...all, media],
        currentGroupName: 'VPN',
      )!;
      expect(servers.others.map((g) => g.name), ['Media']);
      expect(
        nurTrayServers(
          sorted: [...all, media],
          all: [...all, media],
          currentGroupName: 'Media',
        )!.group.name,
        'Media',
      );
    });

    test('global routing lists GLOBAL without the plain selectors', () {
      final global = _global([_direct, _reject, autoEu, poland, _nl]);
      final groups = nurConnectServerGroups([global, ...all], Mode.global);
      final servers = nurTrayServers(sorted: groups, all: [global, ...all])!;
      expect(servers.group.name, 'GLOBAL');
      expect(servers.automatic.map((p) => p.name), ['Auto EU']);
      expect(servers.servers.map((p) => p.name), ['Netherlands']);
    });

    test('no group means no server menu', () {
      expect(nurTrayServers(sorted: const [], all: const []), isNull);
    });
  });
}
