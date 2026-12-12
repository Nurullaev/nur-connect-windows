import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/config.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window/window.dart';

class Window implements WindowPort {
  static Window? _instance;
  bool _supportsPosition = false;
  bool _canPosition = false;
  bool _menuBarMode = false;
  WindowsWindowFit? _windowsFit;

  /// When the app itself last sized the window to fit. Windows may round
  /// that size at fractional scales; until it settles, a measured size that
  /// differs is the system's rounding, not the user dragging the frame.
  DateTime? _fittedAt;
  late final WindowVisibilityController _visibility =
      WindowVisibilityController(
        showWindow: _showWindow,
        hideWindow: _hideWindow,
        isWindowVisible: _isWindowVisible,
        // The menu bar app stays out of the Dock whatever its popover does.
        setSkipTaskbar: (skip) =>
            desktopWindow.setSkipTaskbar(skip || _menuBarMode),
        dockSettleDuration: system.isMacOS
            ? const Duration(seconds: 1)
            : Duration.zero,
      );

  Window._internal();

  factory Window() {
    _instance ??= Window._internal();
    return _instance!;
  }

  Future<void> init(
    int version,
    WindowProps props, {
    bool menuBarMode = false,
  }) async {
    if (!safeModeBuild) {
      if (system.isWindows) {
        for (final scheme in windowsRegisteredSchemes(pre: isPreDesktopApp)) {
          protocol.register(scheme);
        }
      }
      if (system.isLinux) {
        unawaited(protocol.registerLinux(legacyProtocolSchemes));
      }
    }
    await desktopWindow.ensureInitialized();
    if (!system.isMacOS || version > 10) {
      await desktopWindow.setTitleBarStyle(TitleBarStyle.hidden);
    }
    await placeWindow(props);
    await desktopWindow.setPreventClose(true);
    if (menuBarMode) {
      await setMenuBarMode(true);
    }
  }

  bool get isMenuBarMode => _menuBarMode;

  /// macOS only: the window becomes a popover under the status item.
  Future<void> setMenuBarMode(bool enabled) async {
    if (!system.isMacOS || enabled == _menuBarMode) {
      return;
    }
    _menuBarMode = enabled;
    await desktopWindow.setMenuBarMode(enabled);
    await desktopWindow.setSkipTaskbar(enabled);
  }

  /// A window goes back where it was left while its title bar is on a screen.
  /// Otherwise it opens at the top of the primary work area, no taller than it:
  /// centered, a window taller than a small screen put the bar it is dragged
  /// by above the screen, out of reach.
  @visibleForTesting
  Future<void> placeWindow(WindowProps props) async {
    _canPosition = !system.isLinux || await desktopWindow.isPositionSupported();
    _supportsPosition = _canPosition && !system.isMacOS;
    final Rect workArea;
    final List<Display> displays;
    try {
      displays = await screenRetriever.getAllDisplays();
      workArea = workAreaOf(await screenRetriever.getPrimaryDisplay());
    } catch (_) {
      await _resize(props.savedSize ?? defaultWindowSize);
      return;
    }
    if (system.isWindows && displays.isNotEmpty) {
      final display =
          _displayAtTitleBar(props, displays, _windowScale) ??
          displays.firstWhere(
            (d) => workAreaOf(d) == workArea,
            orElse: () => displays.first,
          );
      final fit = WindowsWindowFit.restore(props, display);
      _windowsFit = fit;
      _fittedAt = DateTime.now();
      final saved = restoredWindowPosition(
        props,
        displays: displays,
        currentScale: display.scaleFactor?.toDouble() ?? 1,
      );
      if (saved == null) {
        // The runner starts on the primary display. Keep the title bar at
        // the top when the available height already limits this window.
        await _resize(fit.size);
        final origin = fit.size.height < defaultWindowSize.height
            ? topOfWorkArea(fit.size, workArea)
            : fit.bounds(null).topLeft;
        await desktopWindow.setPosition(origin);
        return;
      }
      final target = fit.bounds(saved);
      // The window plug-in takes coordinates in the *current* monitor's
      // units. Move first, then size at the DPI of the destination.
      final scale = display.scaleFactor?.toDouble() ?? 1;
      await desktopWindow.setPosition(target.topLeft * scale / _windowScale);
      await _resize(target.size);
      return;
    }
    final restored =
        _supportsPosition && props.left != null && props.top != null
        ? restoredWindowPosition(
            props,
            displays: displays,
            currentScale: system.isWindows ? _windowScale : null,
          )
        : null;
    if (restored != null) {
      await _resize(props.size);
      await desktopWindow.setPosition(restored);
      return;
    }
    final size = switch (props.savedSize) {
      final saved? => Size(
        math.min(saved.width, workArea.width),
        math.min(saved.height, workArea.height),
      ),
      null => fittedWindowSize(workArea.size),
    };
    await _resize(size);
    if (_canPosition) {
      await desktopWindow.setPosition(topOfWorkArea(size, workArea));
    }
  }

  /// Windows holds a resize to the minimum size, so on a work area smaller
  /// than that the minimum gives way to the size the window was fitted to.
  Future<void> _resize(Size size) async {
    await desktopWindow.setMinimumSize(
      Size(math.min(380, size.width), math.min(400, size.height)),
    );
    await desktopWindow.setSize(size);
  }

  double get _windowScale =>
      PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;

  @override
  Future<WindowProps?> captureNormalGeometry(WindowProps current) async {
    final states = await Future.wait<bool>([
      desktopWindow.isMaximized(),
      desktopWindow.isFullScreen(),
      desktopWindow.isMinimized(),
    ]);
    if (states.any((state) => state)) {
      return null;
    }

    var bounds = await desktopWindow.getBounds();
    if (!bounds.width.isFinite ||
        !bounds.height.isFinite ||
        bounds.width <= 0 ||
        bounds.height <= 0) {
      return null;
    }
    var preferred = bounds.size;
    final fit = _windowsFit;
    if (system.isWindows && fit != null) {
      final scale = _windowScale;
      final displays = await screenRetriever.getAllDisplays();
      final display = _displayAtTitleBar(
        WindowProps(
          width: bounds.width,
          height: bounds.height,
          left: bounds.left,
          top: bounds.top,
          scale: scale,
        ),
        displays,
        scale,
      );
      if (display != null) {
        final fittedAt = _fittedAt;
        final settling =
            fittedAt != null &&
            DateTime.now().difference(fittedAt) < windowsFitSettleTime;
        final next = fit.update(display, bounds.size, settling: settling);
        if (next.environmentChanged(fit)) {
          final target = next.bounds(bounds.topLeft);
          // A delayed display query must not override a newer user resize.
          if (!identical(_windowsFit, fit) ||
              await desktopWindow.getBounds() != bounds ||
              await desktopWindow.isMaximized() ||
              await desktopWindow.isMinimized() ||
              await desktopWindow.isFullScreen()) {
            return null;
          }
          _fittedAt = DateTime.now();
          await _resize(target.size);
          await desktopWindow.setPosition(target.topLeft);
          bounds = target;
        }
        _windowsFit = next;
        preferred = next.preferred ?? defaultWindowSize;
      }
    }
    final hasValidPosition =
        bounds.left.isFinite && bounds.top.isFinite && _supportsPosition;
    return current.copyWith(
      width: preferred.width,
      height: preferred.height,
      left: hasValidPosition ? bounds.left : current.left,
      top: hasValidPosition ? bounds.top : current.top,
      scale: hasValidPosition && system.isWindows
          ? _windowScale
          : current.scale,
    );
  }

  /// Every desktop runner leaves the window hidden until [init] reveals it, so
  /// a failure before that point would leave the error screen with no window.
  Future<void> showInitFailure({required AsyncCallback onExit}) async {
    await holdBeforeInit(onExit: onExit);
  }

  /// Returns the release, which hands closing back to [init].
  Future<VoidCallback> holdBeforeInit({required AsyncCallback onExit}) async {
    final listener = _InitFailureWindowListener(onExit);
    desktopWindow.addListener(listener);
    await showBeforeInit(preventClose: true);
    return () => desktopWindow.removeListener(listener);
  }

  /// Closing the window then quits the app, which [init] changes later.
  Future<void> showBeforeInit({bool preventClose = false}) async {
    try {
      await desktopWindow.ensureInitialized();
      if (preventClose) {
        await desktopWindow.setPreventClose(true);
      }
      await desktopWindow.setTitleBarStyle(TitleBarStyle.normal);
      if (await desktopWindow.isVisible()) {
        return;
      }
      await desktopWindow.setSize(const Size(680, 580));
      await desktopWindow.center();
      await desktopWindow.show();
      await desktopWindow.focus();
    } catch (e) {
      commonPrint.log(
        'show window before init failed ${e.toString()}',
        logLevel: LogLevel.warning,
      );
    }
  }

  @override
  Future<void> show() => _visibility.show();

  @override
  Future<void> hide() => _visibility.hide();

  @override
  Future<void> toggle() => _visibility.toggle();

  Future<void> _showWindow() async {
    await desktopWindow.show();
    await desktopWindow.focus();
  }

  Future<void> _hideWindow() async {
    await desktopWindow.hide();
  }

  Future<bool> _isWindowVisible() async {
    return desktopWindow.isVisible();
  }

  @override
  Future<void> close() async {
    await desktopWindow.close();
  }

  @override
  void forceExit() {
    exit(0);
  }
}

/// What a display leaves windows, the menu bar, Dock and taskbar taken out.
@visibleForTesting
Rect workAreaOf(Display display) =>
    (display.visiblePosition ?? Offset.zero) &
    (display.visibleSize ?? display.size);

/// Centered across [workArea], against its top edge.
@visibleForTesting
Offset topOfWorkArea(Size window, Rect workArea) => Offset(
  workArea.left + math.max(0, workArea.width - window.width) / 2,
  workArea.top,
);

/// Keeps a margin of the work area around a first window on a small screen.
@visibleForTesting
Size fittedWindowSize(Size visible) => Size(
  math.min(defaultWindowSize.width, visible.width * 0.9),
  math.min(defaultWindowSize.height, visible.height * 0.9),
);

/// On Windows the plugin scales by the window's monitor and screen_retriever by
/// each display's own, so only physical pixels compare across mixed scales.
/// The window is dragged by its top, so that is what has to be on a screen.
@visibleForTesting
Offset? restoredWindowPosition(
  WindowProps props, {
  required List<Display> displays,
  double? currentScale,
}) {
  if (_displayAtTitleBar(props, displays, currentScale) == null) return null;
  final scale = currentScale == null ? 1.0 : props.scale ?? currentScale;
  return Offset(props.left!, props.top!) * scale / (currentScale ?? 1.0);
}

Display? _displayAtTitleBar(
  WindowProps props,
  List<Display> displays,
  double? currentScale,
) {
  if (props.left == null || props.top == null) return null;
  final savedScale = currentScale == null ? 1.0 : props.scale ?? currentScale;
  final topLeft = Offset(props.left!, props.top!) * savedScale;
  final titleBar =
      topLeft +
      Offset(props.size.width / 2, math.min(props.size.height, 32) / 2) *
          savedScale;
  for (final display in displays) {
    if (display.visiblePosition == null) {
      continue;
    }
    final scale = currentScale == null
        ? 1.0
        : display.scaleFactor?.toDouble() ?? 1.0;
    final bounds = workAreaOf(display);
    final physical = Rect.fromLTRB(
      bounds.left * scale,
      bounds.top * scale,
      bounds.right * scale,
      bounds.bottom * scale,
    );
    if (physical.contains(titleBar)) return display;
  }
  return null;
}

/// How long after the app sizes the window a differing size is still taken
/// as the system settling it.
const windowsFitSettleTime = Duration(milliseconds: 1500);

/// Keep the user's requested size separate from the temporary screen limit.
/// A null preference follows the automatic 450 x 900 layout.
class WindowsWindowFit {
  final Display display;
  final Size? preferred;

  const WindowsWindowFit(this.display, this.preferred);

  factory WindowsWindowFit.restore(WindowProps props, Display display) {
    final saved = props.savedSize;
    // Older builds saved the fitted height even when the user never resized
    // the window. Recognize that shape at standard Windows scaling steps.
    final auto =
        saved == null ||
        saved == defaultWindowSize ||
        _wasFitted(saved, display);
    return WindowsWindowFit(display, auto ? null : saved);
  }

  static bool _near(Size a, Size b) =>
      (a.width - b.width).abs() <= 1 && (a.height - b.height).abs() <= 1;

  static bool _wasFitted(Size size, Display display) {
    final area = workAreaOf(display).size;
    if (_near(size, fittedWindowSize(area))) return true;
    final scale = display.scaleFactor?.toDouble() ?? 1;
    final insets = display.size - area as Offset;
    for (final factor in const [1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5, 3.0]) {
      final other = display.size * (scale / factor);
      final work = Size(other.width - insets.dx, other.height - insets.dy);
      if (_near(size, fittedWindowSize(work))) return true;
    }
    return false;
  }

  bool environmentChanged(WindowsWindowFit old) =>
      old.display.id != display.id ||
      old.display.scaleFactor != display.scaleFactor ||
      workAreaOf(old.display) != workAreaOf(display);

  Size get size {
    final area = workAreaOf(display).size;
    final manual = preferred;
    if (manual == null) return fittedWindowSize(area);
    return Size(
      math.min(manual.width, area.width),
      math.min(manual.height, area.height),
    );
  }

  /// [settling] right after the app sized the window itself: a size that
  /// differs then is Windows rounding at a fractional scale, and taking it as
  /// the user's would keep a small window after returning to 100%.
  WindowsWindowFit update(
    Display current,
    Size measured, {
    bool settling = false,
  }) {
    final next = WindowsWindowFit(current, preferred);
    if (settling || next.environmentChanged(this) || _near(measured, size)) {
      return next;
    }
    return WindowsWindowFit(current, measured);
  }

  Rect bounds(Offset? position) {
    final area = workAreaOf(display);
    final target = size;
    final origin = position ?? area.center - target.center(Offset.zero);
    return Rect.fromLTWH(
      origin.dx
          .clamp(area.left, math.max(area.left, area.right - target.width))
          .toDouble(),
      origin.dy
          .clamp(area.top, math.max(area.top, area.bottom - target.height))
          .toDouble(),
      target.width,
      target.height,
    );
  }
}

class _InitFailureWindowListener with WindowListener {
  final AsyncCallback onExit;

  _InitFailureWindowListener(this.onExit);

  @override
  void onWindowClose() => unawaited(onExit());

  @override
  void onWindowShouldTerminate() => unawaited(onExit());
}

/// Serializes visibility requests so a burst of hotkey toggles lands in
/// order, and holds back the Dock-hiding activation policy switch while a
/// preceding regular switch settles: flipping regular → accessory → regular
/// within about a second leaves macOS with stray Dock icons.
class WindowVisibilityController {
  WindowVisibilityController({
    required Future<void> Function() showWindow,
    required Future<void> Function() hideWindow,
    required Future<bool> Function() isWindowVisible,
    required Future<void> Function(bool skip) setSkipTaskbar,
    required this.dockSettleDuration,
  }) : _showWindow = showWindow,
       _hideWindow = hideWindow,
       _isWindowVisible = isWindowVisible,
       _setSkipTaskbar = setSkipTaskbar;

  final Future<void> Function() _showWindow;
  final Future<void> Function() _hideWindow;
  final Future<bool> Function() _isWindowVisible;
  final Future<void> Function(bool skip) _setSkipTaskbar;
  final Duration dockSettleDuration;

  Future<void>? _queue;
  Timer? _dockSettleTimer;
  bool _dockHidePending = false;

  Future<void> show() => _enqueue(_show);

  Future<void> hide() => _enqueue(_hide);

  Future<void> toggle() => _enqueue(() async {
    if (await _isWindowVisible()) {
      await _hide();
    } else {
      await _show();
    }
  });

  Future<void> _enqueue(Future<void> Function() step) {
    final previous = _queue;
    final result = previous == null ? step() : previous.then((_) => step());
    final tail = result.catchError((_) {});
    _queue = tail;
    tail.whenComplete(() {
      if (identical(_queue, tail)) {
        _queue = null;
      }
    });
    return result;
  }

  Future<void> _show() async {
    _dockHidePending = false;
    await _showWindow();
    await _setSkipTaskbar(false);
    _dockSettleTimer?.cancel();
    _dockSettleTimer = dockSettleDuration == Duration.zero
        ? null
        : Timer(dockSettleDuration, _onDockSettled);
  }

  Future<void> _hide() async {
    await _hideWindow();
    if (_dockSettleTimer?.isActive ?? false) {
      _dockHidePending = true;
      return;
    }
    await _setSkipTaskbar(true);
  }

  void _onDockSettled() {
    _dockSettleTimer = null;
    if (!_dockHidePending) {
      return;
    }
    unawaited(
      _enqueue(() async {
        if (!_dockHidePending) {
          return;
        }
        _dockHidePending = false;
        await _setSkipTaskbar(true);
      }),
    );
  }
}

final window = system.isDesktop ? Window() : null;
