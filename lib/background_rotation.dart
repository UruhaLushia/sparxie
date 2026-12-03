import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'app_prefs.dart';
import 'platform_capabilities.dart';
import 'window_state.dart';

class BackgroundRotationController with WidgetsBindingObserver {
  BackgroundRotationController(this._prefs);

  final AppPrefs _prefs;
  final _random = math.Random();
  bool _started = false;
  bool _hasEnteredForeground = false;
  bool _leftForeground = false;
  bool _advancing = false;
  ListenerId? _windowListenerId;

  void start() {
    if (_started) return;
    _started = true;
    final state = WidgetsBinding.instance.lifecycleState;
    _hasEnteredForeground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    if (isDesktopPlatform) {
      _windowListenerId = addDesktopWindowListener(_onWindowEvent);
    }
    unawaited(_advance(BackgroundRotationTrigger.appLaunch));
  }

  void dispose() {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    if (isDesktopPlatform) {
      removeDesktopWindowListener(_windowListenerId);
      _windowListenerId = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (isDesktopPlatform) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _enterForeground();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _leaveForeground();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMinimizedEvent():
        _leaveForeground();
      case WindowRestoredEvent():
        if (!(currentDesktopWindow()?.isMinimized ?? false)) {
          _enterForeground();
        }
      default:
        break;
    }
  }

  void _leaveForeground() {
    if (_hasEnteredForeground) _leftForeground = true;
  }

  void _enterForeground() {
    final shouldAdvance = _hasEnteredForeground && _leftForeground;
    _hasEnteredForeground = true;
    _leftForeground = false;
    if (shouldAdvance) {
      unawaited(_advance(BackgroundRotationTrigger.appResume));
    }
  }

  Future<void> _advance(BackgroundRotationTrigger trigger) async {
    final references = _prefs.backgroundImageReferences;
    if (!_started ||
        _advancing ||
        _prefs.backgroundSource != AppBackgroundSource.image ||
        !_prefs.backgroundRotationEnabled ||
        _prefs.backgroundRotationTrigger != trigger ||
        references.length < 2) {
      return;
    }

    _advancing = true;
    try {
      final count = references.length;
      final current = _prefs.backgroundImageIndex.clamp(0, count - 1).toInt();
      final next = switch (_prefs.backgroundRotationOrder) {
        BackgroundRotationOrder.sequential => (current + 1) % count,
        BackgroundRotationOrder.random => () {
          final candidate = _random.nextInt(count - 1);
          return candidate >= current ? candidate + 1 : candidate;
        }(),
      };
      await _prefs.selectBackgroundImage(next);
    } finally {
      _advancing = false;
    }
  }
}
