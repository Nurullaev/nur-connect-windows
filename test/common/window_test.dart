import 'package:fl_clash/common/window.dart';
import 'package:fl_clash/models/config.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_retriever/screen_retriever.dart';

const _windowChannel = MethodChannel('window');
const _screenChannel = MethodChannel(
  'dev.leanflutter.plugins/screen_retriever',
);

/// A screen whose taskbar takes the bottom 40 pixels.
Map<String, Object> _screen(double width, double height) => {
  'id': 'screen',
  'size': {'width': width, 'height': height},
  'visiblePosition': {'dx': 0.0, 'dy': 0.0},
  'visibleSize': {'width': width, 'height': height - 40},
  'scaleFactor': 1.0,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> calls;
  late List<MethodCall> methodCalls;
  late bool isVisible;
  late bool isMaximized;
  late bool isFullScreen;
  late bool isMinimized;
  late Rect bounds;

  setUp(() {
    calls = <String>[];
    methodCalls = <MethodCall>[];
    isVisible = true;
    isMaximized = false;
    isFullScreen = false;
    isMinimized = false;
    bounds = const Rect.fromLTWH(20, 30, 1000, 800);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowChannel, (call) async {
          calls.add(call.method);
          methodCalls.add(call);
          return switch (call.method) {
            'isEffectSupported' => true,
            'isVisible' => isVisible,
            'isMaximized' => isMaximized,
            'isFullScreen' => isFullScreen,
            'isMinimized' => isMinimized,
            'isPositionSupported' => true,
            'getBounds' => <String, double>{
              'x': bounds.left,
              'y': bounds.top,
              'width': bounds.width,
              'height': bounds.height,
            },
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowChannel, null);
  });

  test('is a singleton so every caller drives the same window', () {
    expect(Window(), same(Window()));
  });

  testWidgets('show raises the window and puts it back on the taskbar', (
    tester,
  ) async {
    await Window().show();

    expect(
      calls,
      containsAllInOrder(<String>['show', 'focus', 'setSkipTaskbar']),
    );
    await tester.pump(const Duration(seconds: 1));
  });

  test('hide drops the window off the taskbar', () async {
    await Window().hide();

    expect(calls, containsAllInOrder(<String>['hide', 'setSkipTaskbar']));
  });

  // Runs before any probe succeeds: the singleton caches a supported effect.
  test('close asks the platform to close the window', () async {
    await Window().close();

    expect(calls, ['close']);
  });

  testWidgets('toggle hides a visible window and shows a hidden one', (
    tester,
  ) async {
    await Window().toggle();

    expect(
      calls,
      containsAllInOrder(<String>['isVisible', 'hide', 'setSkipTaskbar']),
    );

    calls.clear();
    isVisible = false;
    await Window().toggle();

    expect(
      calls,
      containsAllInOrder(<String>['isVisible', 'show', 'setSkipTaskbar']),
    );
    await tester.pump(const Duration(seconds: 1));
  });

  test(
    'normal geometry captures size without compositor-owned position',
    () async {
      const current = WindowProps(width: 800, height: 600, left: 90, top: 70);

      final geometry = await Window().captureNormalGeometry(current);

      expect(
        geometry,
        const WindowProps(width: 1000, height: 800, left: 90, top: 70),
      );
    },
  );

  group('placing the window', () {
    var screen = _screen(1366, 768);

    setUp(() {
      screen = _screen(1366, 768);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_screenChannel, (call) async {
            return switch (call.method) {
              'getPrimaryDisplay' => screen,
              'getAllDisplays' => {
                'displays': [screen],
              },
              _ => null,
            };
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_screenChannel, null);
    });

    List<Map<Object?, Object?>> bounds() => [
      for (final call in methodCalls)
        if (call.method == 'setBounds') call.arguments as Map<Object?, Object?>,
    ];

    test(
      'a first window opens phone-wide at the top of a small screen',
      () async {
        await Window().placeWindow(const WindowProps());

        expect(bounds(), [
          {'width': defaultWindowSize.width, 'height': 728 * 0.9},
          {'x': (1366 - defaultWindowSize.width) / 2, 'y': 0.0},
        ]);
      },
    );

    test('a window taller than the screen, with no place to go back to, is '
        'cut to the screen and opens at its top', () async {
      await Window().placeWindow(const WindowProps(width: 800, height: 1000));

      expect(bounds(), [
        {'width': 800.0, 'height': 728.0},
        {'x': (1366 - 800) / 2, 'y': 0.0},
      ]);
    });

    test(
      'a work area below the minimum size lowers the minimum to fit',
      () async {
        screen = _screen(683, 404);

        await Window().placeWindow(const WindowProps());

        final minimum = methodCalls.lastWhere(
          (call) => call.method == 'setMinimumSize',
        );
        expect(minimum.arguments, {'width': 380.0, 'height': 364 * 0.9});
        expect(bounds().first, {
          'width': defaultWindowSize.width,
          'height': 364 * 0.9,
        });
      },
    );
  });

  group('restoredWindowPosition', () {
    const primary = Display(
      id: 'primary',
      size: Size(1920, 1080),
      visiblePosition: Offset.zero,
      scaleFactor: 1,
    );
    // 2560x1440 physical at 150%, right of the primary: screen_retriever
    // divides its origin by its own scale.
    const secondary = Display(
      id: 'secondary',
      size: Size(1707, 960),
      visiblePosition: Offset(1280, 0),
      scaleFactor: 1.5,
    );

    test('places a window saved on a 150% monitor back on it', () {
      const props = WindowProps(
        width: 800,
        height: 600,
        left: 2200 / 1.5,
        top: 150 / 1.5,
        scale: 1.5,
      );

      final position = restoredWindowPosition(
        props,
        displays: const [primary, secondary],
        currentScale: 1,
      );

      expect(position!.dx, closeTo(2200, 0.001));
      expect(position.dy, closeTo(150, 0.001));
    });

    test('rejects a position no display shows any more', () {
      const props = WindowProps(
        width: 800,
        height: 600,
        left: 2200,
        top: 100,
        scale: 1,
      );

      expect(
        restoredWindowPosition(
          props,
          displays: const [primary],
          currentScale: 1,
        ),
        isNull,
      );
    });

    test('rejects a window whose title bar is above every screen', () {
      const props = WindowProps(width: 800, height: 1000, left: 100, top: -60);

      expect(
        restoredWindowPosition(
          props,
          displays: const [primary],
          currentScale: 1,
        ),
        isNull,
      );
    });

    test('reads a position saved without a scale at the current one', () {
      const props = WindowProps(width: 800, height: 600, left: 100, top: 50);

      expect(
        restoredWindowPosition(
          props,
          displays: const [primary],
          currentScale: 1.25,
        ),
        const Offset(100, 50),
      );
    });

    test('keeps logical coordinates where the platform has them', () {
      const props = WindowProps(
        width: 800,
        height: 600,
        left: 1500,
        top: 100,
        scale: 2,
      );

      expect(
        restoredWindowPosition(props, displays: const [primary, secondary]),
        const Offset(1500, 100),
      );
    });
  });

  group('Windows adaptive size', () {
    const normal = Display(
      id: 'main',
      size: Size(1920, 1080),
      visiblePosition: Offset.zero,
      visibleSize: Size(1920, 1032),
      scaleFactor: 1,
    );
    const large = Display(
      id: 'main',
      size: Size(1280, 720),
      visiblePosition: Offset.zero,
      visibleSize: Size(1280, 672),
      scaleFactor: 1.5,
    );
    const small = Display(
      id: 'left',
      size: Size(1097, 617),
      visiblePosition: Offset(-1097, 0),
      visibleSize: Size(1097, 569),
      scaleFactor: 1.75,
    );

    test('Beelink: expanding from 150% to 100% restores the full height', () {
      final first = WindowsWindowFit.restore(const WindowProps(), large);
      expect(first.size.height, closeTo(604.8, 0.01));
      final changed = first.update(normal, const Size(450, 605));
      expect(changed.size, const Size(450, 900));
      expect(changed.bounds(null), const Rect.fromLTWH(735, 66, 450, 900));
      expect(changed.update(large, changed.size).size, first.size);
    });
    test('restores a legacy auto-fit after a restart on a different scale', () {
      final old = WindowsWindowFit.restore(
        const WindowProps(width: 450, height: 605, scale: 1),
        normal,
      );
      expect(old.size, defaultWindowSize);
      expect(old.bounds(const Offset(1200, 330)).bottom, 1032);
    });
    test('first launch on 1080p always fits, even above 150%', () {
      for (final scale in [1.0, 1.25, 1.5, 1.75, 2.0]) {
        final screen = Display(
          id: 'main',
          size: Size(1920 / scale, 1080 / scale),
          visiblePosition: Offset.zero,
          visibleSize: Size(1920 / scale, 1080 / scale - 48),
          scaleFactor: scale,
        );
        final fit = WindowsWindowFit.restore(const WindowProps(), screen);
        expect(fit.size.width, 450);
        expect(fit.size.height, lessThanOrEqualTo(900));
        expect(
          fit.size.height,
          lessThanOrEqualTo(screen.visibleSize!.height * .9),
        );
        expect(fit.bounds(null).top, greaterThanOrEqualTo(0));
      }
    });
    test('rounding pixels and moving a window do not mark it as custom', () {
      final first = WindowsWindowFit.restore(const WindowProps(), large);
      expect(first.update(large, const Size(450, 604.6667)).preferred, isNull);
      expect(first.update(large, const Size(450, 605)).preferred, isNull);
    });
    test('preserves a manual size on return from a smaller monitor', () {
      final first = WindowsWindowFit.restore(const WindowProps(), normal);
      const manual = Size(714, 810);
      final user = first.update(normal, manual);
      final moved = user.update(small, manual);
      expect(moved.size, const Size(714, 569));
      expect(
        moved.bounds(const Offset(-210, 255)),
        const Rect.fromLTWH(-714, 0, 714, 569),
      );
      expect(
        moved.update(small, moved.size).update(normal, moved.size).size,
        manual,
      );
      expect(
        WindowsWindowFit.restore(
          const WindowProps(width: 714, height: 810),
          normal,
        ).size,
        manual,
      );
    });
    test('a user changing only height keeps it', () {
      final first = WindowsWindowFit.restore(const WindowProps(), normal);
      final user = first.update(normal, const Size(450, 770));
      expect(user.preferred, const Size(450, 770));
      expect(
        user.update(large, user.size).update(normal, const Size(450, 672)).size,
        user.size,
      );
      expect(
        WindowsWindowFit.restore(
          const WindowProps(width: 450, height: 770),
          normal,
        ).size,
        user.size,
      );
    });
    test('rounding right after the app sized the window is not a choice', () {
      final auto = WindowsWindowFit.restore(const WindowProps(), small);
      // Windows answers the fitted size a few pixels off at a fractional scale.
      final rounded = Size(auto.size.width - 3, auto.size.height + 4);
      final settled = auto.update(small, rounded, settling: true);
      expect(settled.preferred, isNull);
      expect(settled.update(normal, settled.size).size, defaultWindowSize);
      // The same change once the window has settled is the user's.
      expect(auto.update(small, rounded).preferred, rounded);
    });
    test('negative origin and taskbar insets stay reachable', () {
      final auto = WindowsWindowFit.restore(const WindowProps(), normal);
      final moved = auto.update(small, auto.size);
      final rect = moved.bounds(const Offset(-200, 200));
      expect(rect.right, 0);
      expect(rect.bottom, closeTo(569, 0.001));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(moved.update(normal, moved.size).size, defaultWindowSize);
    });
    test(
      'keeps auto layout when taskbar or resolution changes without DPI change',
      () {
        const reduced = Display(
          id: 'main',
          size: Size(1366, 768),
          visiblePosition: Offset(0, 40),
          visibleSize: Size(1366, 728),
          scaleFactor: 1,
        );
        final first = WindowsWindowFit.restore(const WindowProps(), normal);
        final next = first.update(reduced, first.size);
        expect(next.bounds(const Offset(999, 0)).top, 40);
        expect(next.size.height, closeTo(655.2, 0.01));
        expect(next.update(normal, next.size).size, defaultWindowSize);
      },
    );
  });

  group('fittedWindowSize', () {
    test('keeps the default window size on a large screen', () {
      expect(fittedWindowSize(const Size(1920, 1040)), defaultWindowSize);
    });

    test('leaves a margin of a small work area', () {
      final size = fittedWindowSize(const Size(1366, 728));
      expect(size.width, defaultWindowSize.width);
      expect(size.height, closeTo(728 * 0.9, 0.001));
    });
  });

  test('maximized geometry is not captured', () async {
    isMaximized = true;

    expect(await Window().captureNormalGeometry(const WindowProps()), isNull);
    expect(calls, isNot(contains('getBounds')));
  });

  test('fullscreen and minimized geometry are not captured', () async {
    isFullScreen = true;
    expect(await Window().captureNormalGeometry(const WindowProps()), isNull);

    isFullScreen = false;
    isMinimized = true;
    expect(await Window().captureNormalGeometry(const WindowProps()), isNull);
  });

  test('the init failure window closes and quits through onExit', () async {
    var exits = 0;

    await Window().showInitFailure(onExit: () async => exits++);

    MethodCall callOf(String method) =>
        methodCalls.firstWhere((call) => call.method == method);
    expect(callOf('setPreventClose').arguments, {'value': true});
    expect(
      (callOf('setTitleBarStyle').arguments as Map)['style'],
      'normal',
      reason: 'the error screen draws no window header of its own',
    );

    for (final event in ['close', 'should-terminate']) {
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _windowChannel.name,
            _windowChannel.codec.encodeMethodCall(
              MethodCall('onEvent', {'name': event}),
            ),
            null,
          );
    }
    expect(
      exits,
      2,
      reason:
          'the macOS runner cancels every quit and closing its last window '
          'leaves the process running, so both have to end in onExit',
    );
  });

  test('a pre-init hold quits on close until it is released', () async {
    var exits = 0;
    Future<void> close() => TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .handlePlatformMessage(
          _windowChannel.name,
          _windowChannel.codec.encodeMethodCall(
            const MethodCall('onEvent', {'name': 'close'}),
          ),
          null,
        );

    final release = await Window().holdBeforeInit(onExit: () async => exits++);
    expect(
      methodCalls
          .firstWhere((call) => call.method == 'setPreventClose')
          .arguments,
      {'value': true},
    );
    await close();
    expect(exits, 1);

    release();
    await close();
    expect(exits, 1);
  });
}
