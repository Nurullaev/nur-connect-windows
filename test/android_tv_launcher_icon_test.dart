import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

String _androidAttribute(String source, String element, String attribute) {
  final elementTag = RegExp('<$element\\b[^>]*>').firstMatch(source)!.group(0)!;
  return RegExp(
    'android:$attribute="([^"]+)"',
  ).firstMatch(elementTag)!.group(1)!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the quick settings tile uses the Nur service icon', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final tile = RegExp(
      r'<service\b[^>]*android:name="\.TileService"[^>]*>',
    ).firstMatch(manifest)!;
    expect(
      _androidAttribute(tile[0]!, 'service', 'icon'),
      '@drawable/ic_service',
    );
  });

  test('TV launcher icons meet density-specific minimum sizes', () async {
    const expectedSizes = {
      'mdpi': 80,
      'hdpi': 120,
      'xhdpi': 160,
      'xxhdpi': 240,
      'xxxhdpi': 320,
    };

    for (final MapEntry(key: density, value: size) in expectedSizes.entries) {
      final file = File(
        'android/app/src/main/res/'
        'mipmap-television-$density/ic_launcher.png',
      );
      expect(file.existsSync(), isTrue, reason: 'missing ${file.path}');

      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(
        (frame.image.width, frame.image.height),
        (size, size),
        reason: file.path,
      );
      frame.image.dispose();
      codec.dispose();
    }
  });

  test('TV adaptive launcher icon stays centered in the safe zone', () {
    final adaptiveIcon = File(
      'android/app/src/main/res/'
      'mipmap-television-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    expect(
      _androidAttribute(adaptiveIcon, 'background', 'drawable'),
      '@color/ic_launcher_background',
    );
    // Nur Connect M: the round mark fills its foreground square and is inset
    // from every side, so the 108 dp layer keeps it inside the 72 dp safe zone.
    expect(
      _androidAttribute(adaptiveIcon, 'inset', 'drawable'),
      '@drawable/ic_launcher_foreground',
    );
    final inset = double.parse(
      _androidAttribute(adaptiveIcon, 'inset', 'inset').replaceAll('%', ''),
    );
    final side = 108 * (1 - 2 * inset / 100);
    final bounds = ui.Rect.fromCenter(
      center: const ui.Offset(54, 54),
      width: side,
      height: side,
    );
    const safeZone = ui.Rect.fromLTWH(18, 18, 72, 72);
    expect(bounds.left, greaterThanOrEqualTo(safeZone.left));
    expect(bounds.top, greaterThanOrEqualTo(safeZone.top));
    expect(bounds.right, lessThanOrEqualTo(safeZone.right));
    expect(bounds.bottom, lessThanOrEqualTo(safeZone.bottom));
  });
}
