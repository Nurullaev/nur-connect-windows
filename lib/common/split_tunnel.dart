import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

/// What a rule line or a Windows file name cannot carry.
final _unsafe = RegExp(r'[,()\\/:*?"<>|\x00-\x1f]');

/// macOS helpers are named like `Termius Helper (Renderer)`, so there the
/// parentheses stay and [_processRules] keeps them out of the rule line.
final _unsafeMacos = RegExp(r'[,\\/:*?"<>|\x00-\x1f]');

final _parentheses = RegExp('[()]');

const _bundleSuffix = '.app';

final _separators = RegExp(r'[\\/]');

/// Torrent clients for Windows that skip the VPN while
/// [SplitTunnelProps.torrentDirect] is on, so their traffic leaves the nodes
/// alone. The Core matches process names ignoring case. Zona downloads
/// through its own bundled Java, which a process name would confuse with
/// every other Java program, so its path is matched instead.
const torrentDirectRules = [
  'PROCESS-NAME,uTorrent.exe,DIRECT',
  'PROCESS-NAME,utorrentie.exe,DIRECT',
  'PROCESS-NAME,utweb.exe,DIRECT',
  'PROCESS-NAME,BitTorrent.exe,DIRECT',
  'PROCESS-NAME,bittorrentie.exe,DIRECT',
  'PROCESS-NAME,btweb.exe,DIRECT',
  'PROCESS-NAME,qbittorrent.exe,DIRECT',
  'PROCESS-NAME,transmission-qt.exe,DIRECT',
  'PROCESS-NAME,transmission-daemon.exe,DIRECT',
  'PROCESS-NAME,deluge.exe,DIRECT',
  'PROCESS-NAME,deluged.exe,DIRECT',
  'PROCESS-NAME,deluge-debug.exe,DIRECT',
  'PROCESS-NAME,deluged-debug.exe,DIRECT',
  'PROCESS-NAME,BitComet.exe,DIRECT',
  'PROCESS-NAME,BitComet_x64.exe,DIRECT',
  'PROCESS-NAME,tixati.exe,DIRECT',
  'PROCESS-NAME,PicoTorrent.exe,DIRECT',
  'PROCESS-NAME,BitLord.exe,DIRECT',
  'PROCESS-NAME,BiglyBT.exe,DIRECT',
  'PROCESS-NAME,Azureus.exe,DIRECT',
  'PROCESS-NAME,FrostWire.exe,DIRECT',
  'PROCESS-NAME,Tribler.exe,DIRECT',
  'PROCESS-NAME,WebTorrent.exe,DIRECT',
  'PROCESS-NAME,mediaget.exe,DIRECT',
  'PROCESS-NAME,uFiler.exe,DIRECT',
  'PROCESS-NAME,ace_engine.exe,DIRECT',
  'PROCESS-NAME,TorrServer-windows-amd64.exe,DIRECT',
  'PROCESS-NAME,TorrServer-windows-386.exe,DIRECT',
  'PROCESS-NAME,TorrServer-windows-arm64.exe,DIRECT',
  'PROCESS-NAME,TorrServer.exe,DIRECT',
  'PROCESS-NAME,Zona.exe,DIRECT',
  r'PROCESS-PATH-WILDCARD,*\Zona\jre\bin\javaw.exe,DIRECT',
];

/// macOS process names are the executables inside .app bundles, not .exe files.
/// The names catch a client started outside its bundle, the paths its helpers:
/// WebTorrent downloads in one of them.
const macosTorrentDirectRules = [
  'PROCESS-NAME,uTorrent,DIRECT',
  'PROCESS-NAME,uTorrent Neo,DIRECT',
  'PROCESS-NAME,utweb,DIRECT',
  'PROCESS-NAME,BitTorrent,DIRECT',
  'PROCESS-NAME,btweb,DIRECT',
  'PROCESS-NAME,qbittorrent,DIRECT',
  'PROCESS-NAME,Transmission,DIRECT',
  'PROCESS-NAME,transmission-daemon,DIRECT',
  'PROCESS-NAME,deluge,DIRECT',
  'PROCESS-NAME,deluged,DIRECT',
  'PROCESS-NAME,WebTorrent,DIRECT',
  'PROCESS-NAME,BiglyBT,DIRECT',
  'PROCESS-NAME,TorrServer,DIRECT',
  'PROCESS-NAME-WILDCARD,TorrServer-*,DIRECT',
  'PROCESS-NAME,qbittorrent-nox,DIRECT',
  'PROCESS-NAME,rtorrent,DIRECT',
  'PROCESS-NAME-WILDCARD,rqbit*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/uTorrent.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/uTorrent Neo.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/uTorrent Web.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/BitTorrent.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/BitTorrent Web.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/qBittorrent.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/Transmission.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/Deluge.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/WebTorrent.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/BiglyBT.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/TorrServer.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/Vuze.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/FrostWire.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/Tribler.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/BitComet.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/BitLord.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/MediaGet.app/*,DIRECT',
  'PROCESS-PATH-WILDCARD,*/moose.app/*,DIRECT',
];

List<String> torrentDirectRulesFor(SupportPlatform platform) =>
    platform == SupportPlatform.MacOS
    ? macosTorrentDirectRules
    : torrentDirectRules;

/// What the split tunnel stores for a picked file: the executable's name, or
/// on macOS the bundle's own, such as `Termius.app`, whose rule covers every
/// process inside it.
String? splitTunnelPickedName(String path, {SupportPlatform? platform}) =>
    (platform ?? SupportPlatform.currentPlatform) == SupportPlatform.MacOS
    ? splitTunnelBundleName(path) ??
          splitTunnelAppName(path, platform: SupportPlatform.MacOS)
    : splitTunnelAppName(path, platform: platform);

/// The outermost .app bundle in a macOS [path], or null outside of one.
/// Helpers are bundles of their own inside the app the user knows.
String? splitTunnelBundleName(String path) {
  for (final part in path.split('/')) {
    if (_isBundle(part)) {
      return splitTunnelAppName(part, platform: SupportPlatform.MacOS);
    }
  }
  return null;
}

bool _isBundle(String name) =>
    name.length > _bundleSuffix.length &&
    name.toLowerCase().endsWith(_bundleSuffix);

/// The rule set the provider's subscription carries for sites that work
/// better without the VPN: banks, state services, marketplaces. The provider
/// edits it in the panel; a profile that lacks it gets no rule naming it.
const directSitesProvider = 'direct-sites';

/// Sends the sites in [directSitesProvider] direct while
/// [SplitTunnelProps.directSites] is on.
const directSitesRule = 'RULE-SET,$directSitesProvider,DIRECT';

/// The file name a split tunnel matches, from a path or a typed name, or null
/// when nothing a rule can carry is left.
String? splitTunnelAppName(String input, {SupportPlatform? platform}) {
  final unsafe =
      (platform ?? SupportPlatform.currentPlatform) == SupportPlatform.MacOS
      ? _unsafeMacos
      : _unsafe;
  final name = input.trim().split(_separators).last.trim();
  if (name.isEmpty ||
      name.length > 255 ||
      name == '.' ||
      name == '..' ||
      unsafe.hasMatch(name)) {
    return null;
  }
  return name;
}

/// The programs [props] names, each once: Windows file names ignore case.
List<String> splitTunnelApps(
  SplitTunnelProps props, {
  SupportPlatform? platform,
}) {
  final seen = <String>{};
  return [
    for (final raw in props.apps)
      if (splitTunnelAppName(raw, platform: platform) case final name?
          when seen.add(name.toLowerCase()))
        name,
  ];
}

/// Whether [name] is in [apps] already, or on macOS its bundle is through the
/// executable's name: `Termius` covers `Termius.app`, see [_processRules].
bool splitTunnelCovers(
  Iterable<String> apps,
  String name, {
  SupportPlatform? platform,
}) {
  final taken = {for (final app in apps) app.toLowerCase()};
  final key = name.toLowerCase();
  if (taken.contains(key)) return true;
  return (platform ?? SupportPlatform.currentPlatform) ==
          SupportPlatform.MacOS &&
      _isBundle(key) &&
      taken.contains(key.substring(0, key.length - _bundleSuffix.length));
}

/// The conditions that match [app], without a target.
///
/// A macOS app often leaves its connections to helpers inside the bundle, so
/// the bundle is matched by path. A bare name, typed or saved before 1.0.16,
/// matches its process and the bundle of the same name. Parentheses would
/// break the Core's OR and NOT rules, and `?` stands for any one character.
List<String> _processRules(String app, SupportPlatform platform) {
  if (platform != SupportPlatform.MacOS) return ['PROCESS-NAME,$app'];
  final pattern = app.replaceAll(_parentheses, '?');
  if (_isBundle(app)) return ['PROCESS-PATH-WILDCARD,*/$pattern/*'];
  return [
    pattern == app ? 'PROCESS-NAME,$app' : 'PROCESS-NAME-WILDCARD,$pattern',
    'PROCESS-PATH-WILDCARD,*/$pattern$_bundleSuffix/*',
  ];
}

/// Direct routing sends nothing through the VPN, so there is nothing to split.
bool splitTunnelActive(
  SplitTunnelProps props,
  Mode mode, {
  SupportPlatform? platform,
}) =>
    props.enabled &&
    mode != Mode.direct &&
    splitTunnelApps(props, platform: platform).isNotEmpty;

/// Torrent clients go direct unless turned off. With only the picked programs
/// on the VPN everything else, torrents included, is direct already, and a
/// torrent client picked there stays on the VPN as the user asked.
bool torrentDirectActive(
  SplitTunnelProps props,
  Mode mode, {
  SupportPlatform? platform,
}) =>
    props.torrentDirect &&
    mode != Mode.direct &&
    !(splitTunnelActive(props, mode, platform: platform) &&
        props.mode == SplitTunnelMode.onlySelected);

/// Local sites go direct unless turned off, for the programs on the VPN too:
/// a bank refuses a foreign address whichever browser opens it.
bool directSitesActive(SplitTunnelProps props, Mode mode) =>
    props.directSites && mode != Mode.direct;

/// Global routing ignores rules, so a split tunnel, the torrent rules or the
/// local sites run the Core on rule routing that ends on GLOBAL, where the
/// picked server stays.
Mode splitTunnelCoreMode(SplitTunnelProps props, Mode mode) =>
    mode == Mode.global &&
        (splitTunnelActive(props, mode) ||
            torrentDirectActive(props, mode) ||
            directSitesActive(props, mode))
    ? Mode.rule
    : mode;

/// The rules a split tunnel, the torrent clients and the local sites put
/// before the profile's own, or in their place under global routing. The Core
/// matches process names ignoring case. [directSitesRule] stays in the list;
/// building the profile drops it when the subscription lacks its rule set.
({List<String> rules, bool replace}) splitTunnelRules(
  SplitTunnelProps props,
  Mode mode, {
  SupportPlatform? platform,
}) {
  final target = platform ?? SupportPlatform.currentPlatform;
  final split = splitTunnelActive(props, mode, platform: target);
  final torrents = torrentDirectActive(props, mode, platform: target);
  final sites = directSitesActive(props, mode);
  if (!split && !torrents && !sites) {
    return (rules: const <String>[], replace: false);
  }
  final apps = [
    if (split)
      for (final app in splitTunnelApps(props, platform: target))
        ..._processRules(app, target),
  ];
  final head = [
    if (split)
      ...switch (props.mode) {
        SplitTunnelMode.onlySelected => [
          apps.length == 1
              ? 'NOT,((${apps.single})),DIRECT'
              : 'NOT,((OR,(${apps.map((app) => '($app)').join(',')}))),DIRECT',
        ],
        SplitTunnelMode.exceptSelected => [
          for (final app in apps) '$app,DIRECT',
        ],
      },
    if (torrents) ...torrentDirectRulesFor(target),
    if (sites) directSitesRule,
  ];
  final replace = mode == Mode.global;
  return (
    rules: [...head, if (replace) 'MATCH,${GroupName.GLOBAL.name}'],
    replace: replace,
  );
}

/// Changes whenever the split tunnel's rules would: empty while it is off.
String splitTunnelKey(SplitTunnelProps props, Mode mode) {
  final (:rules, :replace) = splitTunnelRules(props, mode);
  return rules.isEmpty ? '' : '${replace ? 1 : 0}\n${rules.join('\n')}';
}
