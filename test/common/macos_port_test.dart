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
}
