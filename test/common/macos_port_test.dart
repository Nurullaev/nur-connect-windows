import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Nur home is shared by Windows and macOS', () {
    expect(nurDesktopLayout(SupportPlatform.Windows), isTrue);
    expect(nurDesktopLayout(SupportPlatform.MacOS), isTrue);
    expect(nurDesktopLayout(SupportPlatform.Android), isTrue);
    expect(nurDesktopLayout(SupportPlatform.Linux), isFalse);
  });

  test('macOS process rules do not carry Windows executable names', () {
    final rules = torrentDirectRulesFor(SupportPlatform.MacOS);
    expect(rules, contains('PROCESS-NAME,Transmission,DIRECT'));
    expect(rules, contains('PROCESS-NAME,uTorrent Neo,DIRECT'));
    expect(rules, contains('PROCESS-NAME,qbittorrent,DIRECT'));
    expect(rules.join('\n'), isNot(contains('.exe')));
    expect(rules.join('\n'), isNot(contains('java')));
    expect(torrentDirectRulesFor(SupportPlatform.Windows), hasLength(32));
  });

  test('macOS torrent rules cover the helpers inside each app', () {
    final rules = torrentDirectRulesFor(SupportPlatform.MacOS);
    expect(rules.toSet(), hasLength(rules.length));
    for (final rule in rules) {
      expect(rule, endsWith(',DIRECT'));
      expect(rule.split(','), hasLength(3), reason: rule);
    }
    for (final app in [
      'uTorrent',
      'uTorrent Neo',
      'uTorrent Web',
      'BitTorrent',
      'BitTorrent Web',
      'qBittorrent',
      'Transmission',
      'Deluge',
      'WebTorrent',
      'BiglyBT',
      'TorrServer',
      'Vuze',
      'FrostWire',
      'Tribler',
      'BitComet',
      'BitLord',
      'MediaGet',
      'moose',
    ]) {
      expect(rules, contains('PROCESS-PATH-WILDCARD,*/$app.app/*,DIRECT'));
    }
    // Download managers and players carry ordinary downloads too.
    for (final app in ['Folx', 'Motrix', 'Free Download Manager', 'Stremio']) {
      expect(rules.join('\n'), isNot(contains(app)));
    }
    expect(
      torrentDirectRulesFor(SupportPlatform.Windows).join('\n'),
      isNot(contains('.app/')),
    );
  });
}
