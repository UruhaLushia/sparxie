import 'dart:async';
import 'dart:io' show Platform, exit;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'config_store.dart';

T? _tryNative<T>(T Function() body) {
  try {
    return body();
  } on ArgumentError {
    return null;
  }
}

/// Returns the active desktop [Window], or `null` when unavailable (e.g. in tests).
Window? currentDesktopWindow() =>
    _tryNative<Window?>(() => WindowManager.instance.getCurrent());

/// Registers a process-wide desktop window event listener, or returns `null` when unavailable.
ListenerId? addDesktopWindowListener(
  FutureOr<void> Function(WindowEvent) callback,
) {
  if (currentDesktopWindow() == null) return null;
  return _tryNative(() => WindowManager.instance.addListener(callback));
}

/// Removes a listener registered with [addDesktopWindowListener].
void removeDesktopWindowListener(ListenerId? listenerId) {
  if (listenerId == null) return;
  _tryNative(() => WindowManager.instance.removeListener(listenerId));
}

/// Closes the active desktop window, falling back to flushing and exiting if unsupported.
void closeDesktopWindow() {
  final window = currentDesktopWindow();
  if (window == null) return;
  final closed =
      _tryNative(() => Window.isCloseSupported() && window.close()) ?? false;
  if (!closed) {
    final active = WindowState._active;
    if (active != null) {
      unawaited(active._flushAndDestroy());
    } else {
      exit(0);
    }
  }
}

/// Desktop-only persistence of the OS window's geometry. Mobile/web
/// targets are no-ops.
class WindowState {
  WindowState._(
    this._store,
    this._window,
    this._titleBarHidden,
    this._windowButtonVisibility,
  );

  static WindowState? _active;

  static const _kWidth = 'width';
  static const _kHeight = 'height';
  static const _kX = 'x';
  static const _kY = 'y';
  static const _kMaximized = 'maximized';
  static const _kFullScreen = 'fullscreen';

  static const Size _defaultSize = Size(1100, 720);
  static const Size _minimumSize = Size(380, 600);
  static const double _maxDim = 8192;

  static const Duration _saveDebounce = Duration(milliseconds: 300);

  final JsonStore _store;
  final Window _window;
  bool _titleBarHidden;
  bool _windowButtonVisibility;
  Timer? _saveTimer;
  bool _closing = false;

  Map<String, dynamic> get _s => _store.section('window');

  static bool get _isDesktop =>
      !kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows);

  static WindowState? bind(
    JsonStore store, {
    required bool titleBarHidden,
    required bool windowButtonVisibility,
  }) {
    if (!_isDesktop) return null;
    final window = currentDesktopWindow();
    if (window == null) return null;
    final state = WindowState._(
      store,
      window,
      titleBarHidden,
      windowButtonVisibility,
    );
    state._restore();
    window.addListener(state._onWindowEvent);
    _active = state;
    return state;
  }

  double? _double(String key) {
    final v = _s[key];
    return v is num ? v.toDouble() : null;
  }

  bool _bool(String key) => _s[key] == true;

  void _restore() {
    final width = _double(_kWidth) ?? _defaultSize.width;
    final height = _double(_kHeight) ?? _defaultSize.height;
    final x = _double(_kX);
    final y = _double(_kY);
    final maximized = _bool(_kMaximized);
    final fullscreen = _bool(_kFullScreen);

    final size = Size(
      width.clamp(_minimumSize.width, _maxDim),
      height.clamp(_minimumSize.height, _maxDim),
    );

    _applyTitleBarStyle(
      _titleBarHidden,
      windowButtonVisibility: _windowButtonVisibility,
    );
    if (_window.isFullScreen) _window.isFullScreen = false;
    if (_window.isMaximized) _window.unmaximize();
    if (_window.isMinimized) _window.restore();

    _window.minimumSize = _minimumSize.toNative();
    // setSize + position rather than bounds — the latter's position hint is
    // dropped pre-realize on GTK.
    _window.setSize(size.toNative(), false);
    if (x != null && y != null) {
      _window.position = Offset(x, y).toNative();
    } else {
      _window.center();
    }
    unawaited(
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
        if (fullscreen) {
          _window.isFullScreen = true;
        } else if (maximized) {
          _window.maximize();
        }
        if (!_window.isVisible) _window.show();
        _window.focus();
      }),
    );
  }

  void setTitleBarHidden(bool value, {required bool windowButtonVisibility}) {
    if (value == _titleBarHidden &&
        windowButtonVisibility == _windowButtonVisibility) {
      return;
    }
    _titleBarHidden = value;
    _windowButtonVisibility = windowButtonVisibility;
    _applyTitleBarStyle(value, windowButtonVisibility: windowButtonVisibility);
  }

  void _applyTitleBarStyle(
    bool titleBarHidden, {
    required bool windowButtonVisibility,
  }) {
    // Set titleBarStyle before button visibility; nativeapi resets button
    // visibility to match the style on macOS and Linux.
    _window.titleBarStyle = titleBarHidden
        ? TitleBarStyle.hidden
        : TitleBarStyle.normal;
    _window.isWindowControlButtonsVisible = windowButtonVisibility;
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowResizedEvent() ||
          WindowMovedEvent() ||
          WindowMaximizedEvent() ||
          WindowRestoredEvent() ||
          WindowEnteredFullScreenEvent() ||
          WindowExitedFullScreenEvent():
        _scheduleSave();
      case WindowCloseRequestedEvent(:final request):
        // Cancel the native close so a pending save can flush before exit(0).
        request.cancel();
        unawaited(_flushAndDestroy());
      default:
        break;
    }
  }

  Future<void> _flushAndDestroy() async {
    if (_closing) return;
    _closing = true;
    final timer = _saveTimer;
    if (timer != null && timer.isActive) {
      timer.cancel();
      await _save();
    } else {
      await _store.flush();
    }
    exit(0);
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, _save);
  }

  Future<void> _save() async {
    try {
      final fullscreen = _window.isFullScreen;
      final maximized = !fullscreen && _window.isMaximized;
      final s = _s;
      // Bounds under maximized/fullscreen are the screen's, not the user's
      // floating layout — don't overwrite the saved one.
      if (!maximized && !fullscreen) {
        final bounds = _window.bounds.toRect();
        s[_kWidth] = bounds.width;
        s[_kHeight] = bounds.height;
        s[_kX] = bounds.left;
        s[_kY] = bounds.top;
      }
      s[_kMaximized] = maximized;
      s[_kFullScreen] = fullscreen;
      await _store.flush();
    } catch (e) {
      if (kDebugMode) debugPrint('window state save failed: $e');
    }
  }
}
