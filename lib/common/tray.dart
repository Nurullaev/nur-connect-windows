import 'dart:async';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/foundation.dart' show VoidCallback, visibleForTesting;
import 'package:tray/tray.dart';

import 'app_localizations.dart';
import 'nur_connect_servers.dart';
import 'l10n_labels.dart';
import 'app_ports.dart';
import 'constant.dart';
import 'keyboard.dart';
import 'provider_reader.dart';
import 'system.dart';
import 'window.dart';

class AppTray implements TrayPort {
  static AppTray? _instance;

  final bool isMacOS;
  final bool isWindows;

  bool _isShutDown = false;

  AppTray._internal({required this.isMacOS, required this.isWindows});

  factory AppTray() {
    _instance ??= AppTray._internal(
      isMacOS: system.isMacOS,
      isWindows: system.isWindows,
    );
    return _instance!;
  }

  @visibleForTesting
  factory AppTray.forPlatform({
    required bool isMacOS,
    required bool isWindows,
  }) {
    return AppTray._internal(isMacOS: isMacOS, isWindows: isWindows);
  }

  String get _trayIconSuffix {
    return isWindows ? 'ico' : 'png';
  }

  bool _isTemplate(bool monochrome) => isMacOS && monochrome;

  String _trayIconDir(bool monochrome) {
    if (isWindows) {
      return 'assets/images/tray/windows';
    }
    return _isTemplate(monochrome)
        ? 'assets/images/tray/macos'
        : 'assets/images/tray/unix';
  }

  String getTrayIcon({
    required bool isStart,
    required bool tunEnable,
    required bool safeMode,
    bool monochrome = true,
  }) {
    final status = switch ((
      safeMode,
      _isTemplate(monochrome) || !isStart,
      tunEnable,
    )) {
      (true, _, _) => 4,
      (false, true, _) => 1,
      (false, false, false) => 2,
      (false, false, true) => 3,
    };
    return '${_trayIconDir(monochrome)}/status_$status.$_trayIconSuffix';
  }

  @override
  Future<void> shutdown() async {
    _isShutDown = true;
    // Removing a status item makes macOS forget where the user dragged it in
    // the menu bar; one that goes away with the process keeps its place.
    if (isMacOS) {
      return;
    }
    await Tray.instance.hide();
  }

  @override
  Future<void> update({
    required TrayState trayState,
    required Traffic traffic,
    required ProviderReader read,
  }) async {
    if (_isShutDown) {
      return;
    }
    await Tray.instance.show(
      TraySpec(
        icon: TrayIcon.asset(
          getTrayIcon(
            isStart: trayState.isStart && !trayState.suspended,
            tunEnable: trayState.tunEnable,
            safeMode: trayState.safeMode,
            monochrome: trayState.monochromeTrayIcon,
          ),
          isTemplate: _isTemplate(trayState.monochromeTrayIcon),
          size: isMacOS ? 18 : 16,
        ),
        toolTip: trayState.safeMode
            ? currentAppLocalizations.safeModeAppTitle(appName)
            : appName,
        menu: _buildMenu(trayState: trayState, read: read),
      ),
    );
    await updateTitle(showTrayTitle: trayState.showTrayTitle, traffic: traffic);
  }

  Future<void> updateTitle({
    required bool showTrayTitle,
    required Traffic traffic,
  }) async {
    if (_isShutDown || !isMacOS) {
      return;
    }
    await Tray.instance.setTitle(showTrayTitle ? traffic.trayTitle : '');
  }

  List<TrayMenuItem> _buildMenu({
    required TrayState trayState,
    required ProviderReader read,
  }) {
    final commonAction = read(commonActionProvider.notifier);
    final systemAction = read(systemActionProvider.notifier);
    final setupAction = read(setupActionProvider.notifier);
    final appLocalizations = currentAppLocalizations;
    String? shortcut(HotAction action) => _shortcut(trayState, action);
    final showItem = TrayMenuAction(
      label: appLocalizations.show,
      detail: shortcut(HotAction.view),
      onSelected: () {
        window?.show();
      },
    );
    final restartItem = TrayMenuAction(
      label: appLocalizations.restart,
      onSelected: () {
        systemAction.handleRestart();
      },
    );
    final exitItem = TrayMenuAction(
      label: appLocalizations.exit,
      detail: shortcut(HotAction.exit),
      onSelected: () {
        systemAction.handleExit();
      },
    );

    if (isMacOS) {
      return _buildMacMenu(
        trayState: trayState,
        read: read,
        showItem: showItem,
        restartItem: restartItem,
        exitItem: exitItem,
      );
    }
    return [
      showItem,
      TrayMenuCheckbox(
        label: trayState.isStart
            ? appLocalizations.stop
            : appLocalizations.start,
        checked: false,
        detail: shortcut(HotAction.start),
        onSelected: commonAction.toggleRunning,
      ),
      if (isMacOS)
        TrayMenuCheckbox(
          label: appLocalizations.menuBarMode,
          checked: trayState.menuBarMode,
          onSelected: () => read(appSettingProvider.notifier).update(
            (state) => state.copyWith(menuBarMode: !trayState.menuBarMode),
          ),
        ),
      if (isMacOS)
        TrayMenuCheckbox(
          label: appLocalizations.speedStatistics,
          checked: trayState.showTrayTitle,
          onSelected: commonAction.updateSpeedStatistics,
        ),
      if (isMacOS)
        TrayMenuCheckbox(
          label: appLocalizations.monochromeIcon,
          checked: trayState.monochromeTrayIcon,
          onSelected: commonAction.updateMonochromeTrayIcon,
        ),
      if (trayState.globalModeAllowed) ...[
        const TrayMenuSeparator(),
        for (final mode in Mode.values)
          TrayMenuCheckbox(
            label: mode.label,
            checked: mode == trayState.mode,
            detail: shortcut(switch (mode) {
              Mode.rule => HotAction.ruleMode,
              Mode.global => HotAction.globalMode,
              Mode.direct => HotAction.directMode,
            }),
            onSelected: () {
              unawaited(setupAction.pickMode(mode, ask: false));
            },
          ),
      ],
      const TrayMenuSeparator(),
      if (isMacOS) ..._buildGroupMenu(trayState: trayState, read: read),
      if (trayState.isStart && !trayState.onlyTun) ...[
        TrayMenuCheckbox(
          label: appLocalizations.tun,
          checked: trayState.tunEnable,
          detail: shortcut(HotAction.tun),
          onSelected: systemAction.updateTun,
        ),
        TrayMenuCheckbox(
          label: appLocalizations.systemProxy,
          checked: trayState.systemProxy,
          detail: shortcut(HotAction.proxy),
          onSelected: systemAction.updateSystemProxy,
        ),
        const TrayMenuSeparator(),
      ],
      restartItem,
      exitItem,
    ];
  }

  /// The menu bar keeps to what a user reaches for: routing and the server
  /// in one submenu each, the server list matching the app's own.
  List<TrayMenuItem> _buildMacMenu({
    required TrayState trayState,
    required ProviderReader read,
    required TrayMenuItem showItem,
    required TrayMenuItem restartItem,
    required TrayMenuItem exitItem,
  }) {
    final commonAction = read(commonActionProvider.notifier);
    final systemAction = read(systemActionProvider.notifier);
    final setupAction = read(setupActionProvider.notifier);
    final proxiesAction = read(proxiesActionProvider.notifier);
    final l10n = currentAppLocalizations;
    String? shortcut(HotAction action) => _shortcut(trayState, action);
    final servers = read(trayServersProvider);
    final delays = read(trayDelaysProvider);
    return [
      showItem,
      TrayMenuCheckbox(
        label: trayState.isStart ? l10n.stop : l10n.start,
        checked: false,
        detail: shortcut(HotAction.start),
        onSelected: commonAction.toggleRunning,
      ),
      const TrayMenuSeparator(),
      TrayMenuCheckbox(
        label: l10n.menuBarMode,
        checked: trayState.menuBarMode,
        onSelected: () => read(appSettingProvider.notifier).update(
          (state) => state.copyWith(menuBarMode: !trayState.menuBarMode),
        ),
      ),
      TrayMenuCheckbox(
        label: l10n.speedStatistics,
        checked: trayState.showTrayTitle,
        onSelected: commonAction.updateSpeedStatistics,
      ),
      TrayMenuCheckbox(
        label: l10n.monochromeIcon,
        checked: trayState.monochromeTrayIcon,
        onSelected: commonAction.updateMonochromeTrayIcon,
      ),
      const TrayMenuSeparator(),
      if (trayState.globalModeAllowed)
        TrayMenuSubmenu(
          label: l10n.trayRoutingMode,
          detail: _modeLabel(trayState.mode),
          items: [
            for (final mode in Mode.values)
              TrayMenuCheckbox(
                label: _modeLabel(mode),
                checked: mode == trayState.mode,
                detail: shortcut(switch (mode) {
                  Mode.rule => HotAction.ruleMode,
                  Mode.global => HotAction.globalMode,
                  Mode.direct => HotAction.directMode,
                }),
                onSelected: () {
                  unawaited(setupAction.pickMode(mode, ask: false));
                },
              ),
          ],
        ),
      if (servers != null)
        _buildServerMenu(
          servers,
          trayState: trayState,
          read: read,
          delays: delays,
          onSelected: (groupName, proxyName) {
            proxiesAction.changeProxy(
              groupName: groupName,
              proxyName: proxyName,
            );
          },
        )
      else if (trayState.mode == Mode.direct)
        // Direct routing hides every group; the item stays, inactive, so
        // the menu keeps its shape and says why no server can be picked.
        TrayMenuAction(label: l10n.trayServer, enabled: false),
      if (trayState.groups.isNotEmpty || trayState.mode == Mode.direct)
        TrayMenuAction(
          label: HotAction.delayTest.label,
          detail: shortcut(HotAction.delayTest),
          enabled: trayState.groups.isNotEmpty,
          onSelected: () {
            proxiesAction.delayTestGroups(trayState.groups);
          },
        ),
      const TrayMenuSeparator(),
      if (trayState.isStart && !trayState.onlyTun) ...[
        TrayMenuCheckbox(
          label: l10n.tun,
          checked: trayState.tunEnable,
          detail: shortcut(HotAction.tun),
          onSelected: systemAction.updateTun,
        ),
        TrayMenuCheckbox(
          label: l10n.systemProxy,
          checked: trayState.systemProxy,
          detail: shortcut(HotAction.proxy),
          onSelected: systemAction.updateSystemProxy,
        ),
        const TrayMenuSeparator(),
      ],
      restartItem,
      exitItem,
    ];
  }

  String _modeLabel(Mode mode) =>
      mode == Mode.rule ? currentAppLocalizations.trayModeRule : mode.label;

  TrayMenuSubmenu _buildServerMenu(
    NurTrayServers servers, {
    required TrayState trayState,
    required ProviderReader read,
    required Map<String, Map<String, int>> delays,
    required void Function(String groupName, String proxyName) onSelected,
  }) {
    final group = servers.group;
    final selected = read(selectedProxyNameProvider(group.name));
    final groupDelays = delays[group.name] ?? const {};
    TrayMenuCheckbox entry(Proxy proxy) => TrayMenuCheckbox(
      label: proxy.name,
      checked: proxy.name == selected,
      detail: _msText(groupDelays[proxy.name]),
      onSelected: () => onSelected(group.name, proxy.name),
    );
    return TrayMenuSubmenu(
      label: currentAppLocalizations.trayServer,
      detail: selected == null ? null : _shortened(selected),
      // Direct routing passes no traffic through a server to pick.
      enabled: trayState.mode != Mode.direct,
      items: [
        for (final proxy in servers.automatic) entry(proxy),
        if (servers.automatic.isNotEmpty && servers.servers.isNotEmpty)
          const TrayMenuSeparator(),
        for (final proxy in servers.servers) entry(proxy),
        if (servers.others.isNotEmpty) ...[
          const TrayMenuSeparator(),
          TrayMenuAction(
            label: currentAppLocalizations.trayOtherGroups,
            enabled: false,
          ),
          for (final other in servers.others)
            _buildGroupSubmenu(
              other,
              selectedName: read(selectedProxyNameProvider(other.name)),
              delays: delays[other.name] ?? const {},
              onSelected: (proxyName) => onSelected(other.name, proxyName),
              onMore: () {
                read(
                  proxiesActionProvider.notifier,
                ).updateCurrentGroupName(other.name);
                read(
                  currentPageLabelProvider.notifier,
                ).toPage(PageLabel.proxies);
                window?.show();
              },
            ),
        ],
      ],
    );
  }

  /// Long server names would widen the whole menu bar menu.
  static String _shortened(String name, [int max = 28]) =>
      name.length <= max ? name : '${name.substring(0, max - 1)}…';

  String? _msText(int? delay) {
    if (delay == null) {
      return null;
    }
    return delay > 0
        ? currentAppLocalizations.trayDelayMs(delay)
        : delayFailureText(delay, currentAppLocalizations);
  }

  String? _shortcut(TrayState trayState, HotAction action) {
    final hotKey = trayState.hotKeys[action];
    final key = hotKey?.key;
    if (hotKey == null || key == null) {
      return null;
    }
    return ShortcutLabels(
      isMacOS: isMacOS,
      isWindows: isWindows,
    ).text(hotKey.modifiers, key);
  }

  String? _delayText(int? delay) {
    if (delay == null) {
      return null;
    }
    return delay > 0
        ? '$delay'
        : delayFailureText(delay, currentAppLocalizations);
  }

  List<TrayMenuItem> _buildGroupMenu({
    required TrayState trayState,
    required ProviderReader read,
  }) {
    if (trayState.groups.isEmpty) {
      return const [];
    }
    final delays = read(trayDelaysProvider);
    final proxiesAction = read(proxiesActionProvider.notifier);
    return [
      for (final group in trayState.groups)
        _buildGroupSubmenu(
          group,
          selectedName: read(selectedProxyNameProvider(group.name)),
          delays: delays[group.name] ?? const {},
          onSelected: (proxyName) {
            proxiesAction.changeProxy(
              groupName: group.name,
              proxyName: proxyName,
            );
          },
          onMore: () {
            proxiesAction.updateCurrentGroupName(group.name);
            read(currentPageLabelProvider.notifier).toPage(PageLabel.proxies);
            window?.show();
          },
        ),
      TrayMenuAction(
        label: HotAction.delayTest.label,
        detail: _shortcut(trayState, HotAction.delayTest),
        onSelected: () {
          proxiesAction.delayTestGroups(trayState.groups);
        },
      ),
      const TrayMenuSeparator(),
    ];
  }

  TrayMenuSubmenu _buildGroupSubmenu(
    Group group, {
    required String? selectedName,
    required Map<String, int> delays,
    required void Function(String proxyName) onSelected,
    required VoidCallback onMore,
  }) {
    final shown = group.trayProxies(selectedName);
    final hidden = group.all.length - shown.length;
    return TrayMenuSubmenu(
      label: group.name,
      detail: isMacOS
          ? _msText(delays[selectedName])
          : _delayText(delays[selectedName]),
      items: [
        for (final proxy in shown)
          TrayMenuCheckbox(
            label: proxy.name,
            checked: selectedName == proxy.name,
            detail: isMacOS
                ? _msText(delays[proxy.name])
                : _delayText(delays[proxy.name]),
            onSelected: () {
              onSelected(proxy.name);
            },
          ),
        if (hidden > 0) ...[
          const TrayMenuSeparator(),
          TrayMenuAction(
            label: '${currentAppLocalizations.more} ($hidden)…',
            onSelected: onMore,
          ),
        ],
      ],
    );
  }
}

final appTray = system.isDesktop ? AppTray() : null;
