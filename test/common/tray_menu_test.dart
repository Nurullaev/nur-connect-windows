import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/l10n_labels.dart';
import 'package:fl_clash/common/nur_connect_servers.dart';
import 'package:fl_clash/common/tray.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:riverpod/riverpod.dart';
import 'package:tray/tray.dart';

import '../helpers/app_paths.dart';

const _channel = MethodChannel('tray');

const _proxyGroup = Group(
  name: 'Proxy',
  type: GroupType.Selector,
  all: [
    Proxy(name: 'A', type: 'Direct'),
    Proxy(name: 'B', type: 'Direct'),
    Proxy(name: 'C', type: 'Direct'),
  ],
);

HotKeyAction _bind(HotAction action, PhysicalKeyboardKey key) {
  return HotKeyAction(
    action: action,
    key: key.usbHidUsage,
    modifiers: const {KeyboardModifier.control, KeyboardModifier.shift},
  );
}

TrayState _trayState({
  bool isStart = false,
  bool tunEnable = false,
  bool systemProxy = false,
  bool autoLaunch = false,
  bool showTrayTitle = false,
  bool monochromeTrayIcon = true,
  bool safeMode = false,
  Mode mode = Mode.rule,
  List<Group> groups = const [],
  Map<HotAction, HotKeyAction> hotKeys = const {},
  bool globalModeAllowed = true,
  bool onlyTun = false,
}) {
  return TrayState(
    mode: mode,
    port: 7890,
    autoLaunch: autoLaunch,
    systemProxy: systemProxy,
    tunEnable: tunEnable,
    isStart: isStart,
    groups: groups,
    selectedMap: const {},
    showTrayTitle: showTrayTitle,
    monochromeTrayIcon: monochromeTrayIcon,
    safeMode: safeMode,
    hotKeys: hotKeys,
    globalModeAllowed: globalModeAllowed,
    onlyTun: onlyTun,
  );
}

List<Map<Object?, Object?>> _items(MethodCall? call) {
  final menu = (call?.arguments as Map?)?['menu'] as List?;
  return menu?.cast<Map<Object?, Object?>>() ?? const [];
}

Map<Object?, Object?> _item(MethodCall? call, String label) {
  return _items(call).firstWhere((item) => item['label'] == label);
}

List<String> _labels(MethodCall? call) {
  return _items(call).map((item) => item['label']).whereType<String>().toList();
}

Map<Object?, Object?> _submenu(MethodCall? call, String label) => _items(
  call,
).firstWhere((item) => item['type'] == 'submenu' && item['label'] == label);

List<Map<Object?, Object?>> _children(Map<Object?, Object?> submenu) =>
    (submenu['items'] as List).cast<Map<Object?, Object?>>();

const _vpn = Group(
  name: 'VPN',
  type: GroupType.Selector,
  now: 'Auto EU',
  all: [
    Proxy(name: 'Auto EU', type: 'URLTest'),
    Proxy(name: 'Bypass LTE', type: 'URLTest'),
    Proxy(name: 'Netherlands', type: 'vless'),
    Proxy(name: 'Poland', type: 'Selector'),
  ],
);

NurTrayServers _servers({List<Group> others = const []}) => (
  group: _vpn,
  automatic: const [
    Proxy(name: 'Auto EU', type: 'URLTest'),
    Proxy(name: 'Bypass LTE', type: 'URLTest'),
  ],
  servers: const [
    Proxy(name: 'Netherlands', type: 'vless'),
    Proxy(name: 'Poland', type: 'Selector'),
  ],
  others: others,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late ProviderContainer container;
  late AppTray tray;

  late Directory root;

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('tray_menu_test');
    await useAppPaths(root);
    await AppLocalizations.load(const Locale('en'));
  });

  tearDownAll(() {
    // The shared system temp dir is not exclusively ours; another suite running
    // alongside this one can take the tree out from under the teardown, either
    // before the check or between the check and the delete.
    try {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    } on FileSystemException {
      return;
    }
  });

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    calls = [];
    tray = AppTray.forPlatform(isMacOS: true, isWindows: false);
    container = ProviderContainer();
    Tray.instance.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    container.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  MethodCall? showCall() {
    for (final call in calls.reversed) {
      if (call.method == 'show') {
        return call;
      }
    }
    return null;
  }

  Future<void> update(TrayState trayState, {AppTray? on}) {
    return (on ?? tray).update(
      trayState: trayState,
      traffic: const Traffic(),
      read: container.read,
    );
  }

  test(
    'SystemAction.updateTray builds the menu without reading itself',
    () async {
      globalState.container = container;
      trayPort = tray;
      addTearDown(() => trayPort = null);

      await container.read(systemActionProvider.notifier).updateTray();

      expect(showCall(), isNotNull);
      expect(_labels(showCall()), contains(currentAppLocalizations.exit));
    },
  );

  test('builds the stopped menu without the running-only toggles', () async {
    await update(_trayState());

    final labels = _labels(showCall());
    final l10n = currentAppLocalizations;
    expect(labels, contains(l10n.show));
    expect(labels, contains(l10n.start));
    expect(labels, isNot(contains(l10n.autoLaunch)));
    expect(labels, isNot(contains(l10n.copyEnvVar)));
    expect(labels, contains(l10n.exit));
    expect(labels.indexOf(l10n.restart), labels.indexOf(l10n.exit) - 1);
    expect(labels, isNot(contains(l10n.tun)));
    expect(labels, isNot(contains(l10n.systemProxy)));
  });

  test('adds TUN and system proxy toggles once the core is running', () async {
    await update(_trayState(isStart: true));

    final labels = _labels(showCall());
    final l10n = currentAppLocalizations;
    expect(labels, contains(l10n.stop), reason: 'start flips to stop');
    expect(labels, contains(l10n.tun));
    expect(labels, contains(l10n.systemProxy));
  });

  test('onlytun leaves the TUN and system proxy toggles out', () async {
    await update(_trayState(isStart: true, onlyTun: true));

    final labels = _labels(showCall());
    final l10n = currentAppLocalizations;
    expect(labels, contains(l10n.stop));
    expect(labels, isNot(contains(l10n.tun)));
    expect(labels, isNot(contains(l10n.systemProxy)));
  });

  group('safe mode', () {
    test('keeps the full menu', () async {
      await update(_trayState(isStart: true, safeMode: true));

      final labels = _labels(showCall());
      final l10n = currentAppLocalizations;
      expect(labels, contains(l10n.stop));
      expect(labels, contains(l10n.tun));
      expect(labels, contains(l10n.systemProxy));
    });

    test('names the mode in the tooltip and ships the safe icon', () async {
      await update(_trayState(isStart: true, safeMode: true));

      final arguments = showCall()!.arguments as Map;
      final l10n = currentAppLocalizations;
      expect(arguments['toolTip'], l10n.safeModeAppTitle(appName));
      final reps = ((arguments['icon'] as Map)['reps'] as List).cast<Map>();
      final base = reps.firstWhere((rep) => rep['scale'] == 1.0);
      expect(
        base['bytes'],
        base64Encode(
          File('assets/images/tray/macos/status_4.png').readAsBytesSync(),
        ),
      );
    });
  });

  test('offers every outbound mode in one routing submenu', () async {
    await update(_trayState(mode: Mode.global));

    final routing = _submenu(
      showCall(),
      currentAppLocalizations.trayRoutingMode,
    );
    expect(routing['detail'], Mode.global.label);
    final modes = _children(routing);
    expect(modes.map((item) => item['label']), [
      currentAppLocalizations.trayModeRule,
      Mode.global.label,
      Mode.direct.label,
    ]);
    expect(
      modes.where((item) => item['checked'] == true).map((i) => i['label']),
      [Mode.global.label],
    );
    // The modes no longer crowd the top level.
    expect(_labels(showCall()), isNot(contains(Mode.global.label)));
  });

  test('drops the mode choice when the panel forbids global mode', () async {
    await update(_trayState(globalModeAllowed: false));

    final labels = _labels(showCall());
    for (final mode in Mode.values) {
      expect(labels, isNot(contains(Intl.message(mode.name))));
    }
    expect(labels, isNot(contains(currentAppLocalizations.trayRoutingMode)));
  });

  test('sends icon, tooltip and menu in a single show call', () async {
    await update(_trayState(isStart: true, tunEnable: true));

    final showCalls = calls.where((call) => call.method == 'show').toList();
    expect(showCalls, hasLength(1));

    final arguments = showCalls.single.arguments as Map;
    expect(arguments['toolTip'], appName);
    expect(arguments['menu'], isNotEmpty);
    final reps = ((arguments['icon'] as Map)['reps'] as List).cast<Map>();
    expect(reps.map((rep) => rep['scale']), containsAll([1.0, 2.0, 3.0, 4.0]));
    expect(reps.map((rep) => rep['bytes']), everyElement(isNotEmpty));
    expect((arguments['icon'] as Map)['isTemplate'], isTrue);
  });

  test('ships the color status icon once monochrome is off', () async {
    await update(
      _trayState(isStart: true, tunEnable: true, monochromeTrayIcon: false),
    );

    final arguments = showCall()!.arguments as Map;
    expect((arguments['icon'] as Map)['isTemplate'], isFalse);
    final reps = ((arguments['icon'] as Map)['reps'] as List).cast<Map>();
    final base = reps.firstWhere((rep) => rep['scale'] == 1.0);
    expect(
      base['bytes'],
      base64Encode(
        File('assets/images/tray/unix/status_3.png').readAsBytesSync(),
      ),
    );
    expect(
      _item(showCall(), currentAppLocalizations.monochromeIcon)['checked'],
      isFalse,
    );
  });

  test('skips the platform call when the tray state is unchanged', () async {
    await update(_trayState(isStart: true));
    await update(_trayState(isStart: true));

    expect(calls.where((call) => call.method == 'show'), hasLength(1));
  });

  test('menu item ids are stable across identical rebuilds', () async {
    await update(_trayState());
    final first = _items(showCall()).map((item) => item['id']).toList();

    Tray.instance.resetForTesting();
    calls.clear();

    await update(_trayState());
    final second = _items(showCall()).map((item) => item['id']).toList();

    expect(second, first);
    expect(first.first, 1024);
  });

  test('one server menu lists automatic choices, a separator, then the '
      'servers, and names the pick beside it', () async {
    container.dispose();
    container = ProviderContainer(
      overrides: [
        trayServersProvider.overrideWithValue(_servers()),
        selectedProxyNameProvider('VPN').overrideWithValue('Poland'),
      ],
    );
    await update(_trayState(groups: [_vpn]));

    final labels = _labels(showCall());
    // No technical group reaches the top level.
    expect(labels, isNot(contains('VPN')));
    expect(labels, isNot(contains('Auto EU')));
    final menu = _submenu(showCall(), currentAppLocalizations.trayServer);
    expect(menu['detail'], 'Poland');
    expect(menu['enabled'], isTrue);
    final children = _children(menu);
    expect(children.map((item) => item['type'] ?? item['label']).toList(), [
      'checkbox',
      'checkbox',
      'separator',
      'checkbox',
      'checkbox',
    ]);
    expect(children.map((item) => item['label']).whereType<String>().toList(), [
      'Auto EU',
      'Bypass LTE',
      'Netherlands',
      'Poland',
    ]);
    expect(
      children.where((item) => item['checked'] == true).map((i) => i['label']),
      ['Poland'],
    );
  });

  test('direct routing leaves the server menu disabled', () async {
    container.dispose();
    container = ProviderContainer(
      overrides: [trayServersProvider.overrideWithValue(_servers())],
    );
    await update(_trayState(mode: Mode.direct, groups: [_vpn]));

    expect(
      _submenu(showCall(), currentAppLocalizations.trayServer)['enabled'],
      isFalse,
    );
  });

  test('direct routing, which shows no group, keeps the server and delay '
      'entries in place but inactive', () async {
    container.dispose();
    container = ProviderContainer(
      overrides: [trayServersProvider.overrideWithValue(null)],
    );
    await update(_trayState(mode: Mode.direct, groups: const []));

    final items = _items(showCall());
    Map<Object?, Object?> item(String label) =>
        items.firstWhere((entry) => entry['label'] == label);
    final l10n = currentAppLocalizations;
    expect(item(l10n.trayServer)['enabled'], isFalse);
    expect(item(HotAction.delayTest.label)['enabled'], isFalse);
    final labels = _labels(showCall());
    expect(
      labels.indexOf(l10n.trayServer),
      labels.indexOf(l10n.trayRoutingMode) + 1,
    );
  });

  test('a group of thousands lists the first hundred and offers the rest '
      'in the app', () async {
    final big = Group(
      name: 'Big',
      type: GroupType.Selector,
      all: [for (var i = 0; i < 2000; i++) Proxy(name: 'P$i', type: 'Direct')],
    );
    container.dispose();
    container = ProviderContainer(
      overrides: [
        trayServersProvider.overrideWithValue(_servers(others: [big])),
      ],
    );
    await update(_trayState(groups: [_vpn, big]));

    // A group the main list does not cover stays reachable below the servers.
    final menu = _children(
      _submenu(showCall(), currentAppLocalizations.trayServer),
    );
    expect(
      menu.map((item) => item['label']),
      contains(currentAppLocalizations.trayOtherGroups),
    );
    final submenu = menu.firstWhere((item) => item['label'] == 'Big');
    final children = _children(submenu);
    final proxies = children.where((item) => item['type'] == 'checkbox');
    expect(proxies, hasLength(trayProxyLimit));
    expect(children.last['label'], 'More (1900)…');
  });

  test('a pick beyond the hundred takes the last place', () {
    final group = Group(
      name: 'Big',
      type: GroupType.Selector,
      all: [for (var i = 0; i < 300; i++) Proxy(name: 'P$i', type: 'Direct')],
    );

    final shown = group.trayProxies('P250');

    expect(shown, hasLength(trayProxyLimit));
    expect(shown.first.name, 'P0');
    expect(shown.last.name, 'P250');
    expect(group.trayProxies('P5').last.name, 'P99');
  });

  test('shows each bound hotkey dimmed beside its entry', () async {
    await update(
      _trayState(
        isStart: true,
        hotKeys: {
          HotAction.view: _bind(HotAction.view, PhysicalKeyboardKey.keyV),
          HotAction.globalMode: _bind(
            HotAction.globalMode,
            PhysicalKeyboardKey.keyG,
          ),
          HotAction.tun: _bind(HotAction.tun, PhysicalKeyboardKey.keyT),
        },
      ),
    );

    final l10n = currentAppLocalizations;
    final call = showCall();
    expect(_item(call, l10n.show)['detail'], '⌃⇧V');
    final modes = _children(_submenu(call, l10n.trayRoutingMode));
    Map<Object?, Object?> mode(String label) =>
        modes.firstWhere((item) => item['label'] == label);
    expect(mode(Mode.global.label)['detail'], '⌃⇧G');
    expect(_item(call, l10n.tun)['detail'], '⌃⇧T');
    expect(_item(call, l10n.exit), isNot(contains('detail')));
    expect(mode(l10n.trayModeRule), isNot(contains('detail')));
  });

  test('the server menu shows each delay in ms', () async {
    container.dispose();
    container = ProviderContainer(
      overrides: [
        trayServersProvider.overrideWithValue(_servers()),
        selectedProxyNameProvider('VPN').overrideWithValue('Auto EU'),
        trayDelaysProvider.overrideWithValue({
          'VPN': {'Auto EU': 55, 'Bypass LTE': -1, 'Netherlands': -2},
        }),
      ],
    );
    await update(_trayState(groups: [_vpn]));

    final menu = _submenu(showCall(), currentAppLocalizations.trayServer);
    expect(menu['detail'], 'Auto EU');
    final children = _children(
      menu,
    ).where((item) => item['type'] != 'separator');
    expect(children.map((item) => item['detail']), [
      currentAppLocalizations.trayDelayMs(55),
      currentAppLocalizations.timeout,
      currentAppLocalizations.delayFailed,
      null,
    ]);
    expect(currentAppLocalizations.trayDelayMs(55), '55 ms');
  });

  test('a delay test entry follows the groups', () async {
    container.dispose();
    container = ProviderContainer(
      overrides: [trayServersProvider.overrideWithValue(_servers())],
    );
    await update(
      _trayState(
        groups: [_proxyGroup],
        hotKeys: {
          HotAction.delayTest: _bind(
            HotAction.delayTest,
            PhysicalKeyboardKey.keyD,
          ),
        },
      ),
    );

    final items = _items(showCall());
    final index = items.indexWhere(
      (item) => item['label'] == currentAppLocalizations.trayServer,
    );
    expect(items[index + 1]['label'], HotAction.delayTest.label);
    expect(items[index + 1]['detail'], '⌃⇧D');
  });

  group('a platform that is not macOS', () {
    late AppTray windows;

    setUp(() {
      windows = AppTray.forPlatform(isMacOS: false, isWindows: true);
    });

    test('gets a plain icon, no group submenus and no speed toggle', () async {
      await update(
        _trayState(
          isStart: true,
          groups: [
            const Group(
              name: 'Proxy',
              type: GroupType.Selector,
              all: [Proxy(name: 'A', type: 'Direct')],
            ),
          ],
        ),
        on: windows,
      );

      final arguments = showCall()!.arguments as Map;
      expect((arguments['icon'] as Map)['isTemplate'], isFalse);
      expect(
        _items(showCall()).where((item) => item['type'] == 'submenu'),
        isEmpty,
      );
      expect(
        _labels(showCall()),
        isNot(contains(currentAppLocalizations.speedStatistics)),
      );
      expect(
        _labels(showCall()),
        isNot(contains(currentAppLocalizations.monochromeIcon)),
      );
      expect(_labels(showCall()), isNot(contains(HotAction.delayTest.label)));
    });

    test('joins modifiers with + in the hotkey hints', () async {
      await update(
        _trayState(
          hotKeys: {
            HotAction.view: _bind(HotAction.view, PhysicalKeyboardKey.keyV),
          },
        ),
        on: windows,
      );

      expect(
        _item(showCall(), currentAppLocalizations.show)['detail'],
        'Ctrl+Shift+V',
      );
    });

    test('never pushes a tray title', () async {
      await windows.updateTitle(showTrayTitle: true, traffic: const Traffic());

      expect(calls.where((call) => call.method == 'setTitle'), isEmpty);
    });
  });
}
