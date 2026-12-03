import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../platform_capabilities.dart';
import '../window_state.dart';
import 'app_background.dart';

class DesktopTitleBarFrame extends StatefulWidget {
  const DesktopTitleBarFrame({
    super.key,
    required this.showTitleBar,
    required this.enableContentDragging,
    required this.child,
  });

  final bool showTitleBar;
  final bool enableContentDragging;
  final Widget child;

  @override
  State<DesktopTitleBarFrame> createState() => _DesktopTitleBarFrameState();
}

class _DesktopTitleBarFrameState extends State<DesktopTitleBarFrame> {
  var _maximized = false;
  var _fullScreen = false;
  var _listening = false;
  ListenerId? _listenerId;

  @override
  void initState() {
    super.initState();
    _updateListener();
  }

  @override
  void didUpdateWidget(DesktopTitleBarFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showTitleBar != widget.showTitleBar ||
        oldWidget.enableContentDragging != widget.enableContentDragging) {
      _updateListener();
    }
  }

  @override
  void dispose() {
    removeDesktopWindowListener(_listenerId);
    _listenerId = null;
    super.dispose();
  }

  void _updateListener() {
    final shouldListen =
        supportsCustomTitleBar &&
        (widget.showTitleBar || widget.enableContentDragging);
    if (shouldListen == _listening) return;
    _listening = shouldListen;
    if (shouldListen) {
      _listenerId = addDesktopWindowListener(_onWindowEvent);
      _syncWindowState();
    } else {
      removeDesktopWindowListener(_listenerId);
      _listenerId = null;
    }
  }

  void _syncWindowState() {
    final window = currentDesktopWindow();
    if (window == null) return;
    _maximized = window.isMaximized;
    _fullScreen = window.isFullScreen;
  }

  void _onWindowEvent(WindowEvent event) {
    if (!mounted) return;
    switch (event) {
      case WindowMaximizedEvent():
        if (!_maximized) setState(() => _maximized = true);
      case WindowRestoredEvent():
        final maximized = currentDesktopWindow()?.isMaximized ?? false;
        if (maximized != _maximized) setState(() => _maximized = maximized);
      case WindowEnteredFullScreenEvent():
        if (!_fullScreen) setState(() => _fullScreen = true);
      case WindowExitedFullScreenEvent():
        if (_fullScreen) setState(() => _fullScreen = false);
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final contentDragging =
        supportsCustomTitleBar && widget.enableContentDragging && !_fullScreen;
    final content =
        !supportsCustomTitleBar || !widget.showTitleBar || _fullScreen
        ? widget.child
        : isMacOSPlatform
        ? _MacCustomTitleBar(child: widget.child)
        : _CustomTitleBar(maximized: _maximized, child: widget.child);
    return _DesktopTitleBarScope(
      contentDragging: contentDragging,
      child: content,
    );
  }
}

class _MacCustomTitleBar extends StatefulWidget {
  const _MacCustomTitleBar({required this.child});

  final Widget child;

  @override
  State<_MacCustomTitleBar> createState() => _MacCustomTitleBarState();
}

class _MacCustomTitleBarState extends State<_MacCustomTitleBar> {
  static const _fallbackHeight = 28.0;

  var _height = _fallbackHeight;

  @override
  void initState() {
    super.initState();
    final window = currentDesktopWindow();
    if (window != null) {
      final height = window.contentBounds.y - window.bounds.y;
      if (height > 0) _height = height.roundToDouble();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaceTheme = AppSurfaceTheme.of(context);
    return Column(
      children: [
        SizedBox(
          height: _height,
          child: AppSurfaceBackdrop(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surfaceTheme.chromeColor(scheme.surface),
                border: Border(
                  bottom: surfaceTheme.outlineSide(
                    scheme.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DragToMoveArea(child: SizedBox.expand()),
                  ),
                  IgnorePointer(
                    child: Center(
                      child: Text(
                        'Sparxie',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Route transitions and composited background followers may transform
        // beyond their layout bounds. Keep them below the window chrome.
        Expanded(child: ClipRect(child: widget.child)),
      ],
    );
  }
}

class _CustomTitleBar extends StatelessWidget {
  const _CustomTitleBar({required this.maximized, required this.child});

  final bool maximized;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaceTheme = AppSurfaceTheme.of(context);
    final brightness = theme.brightness;
    return Column(
      children: [
        SizedBox(
          height: 40,
          child: AppSurfaceBackdrop(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surfaceTheme.chromeColor(scheme.surface),
                border: Border(
                  bottom: surfaceTheme.outlineSide(
                    scheme.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DragToMoveArea(
                      child: Center(
                        child: Text(
                          'Sparxie',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WindowCaptionButton.minimize(
                          brightness: brightness,
                          onPressed: () => currentDesktopWindow()?.minimize(),
                        ),
                        if (maximized)
                          WindowCaptionButton.unmaximize(
                            brightness: brightness,
                            onPressed: () =>
                                currentDesktopWindow()?.unmaximize(),
                          )
                        else
                          WindowCaptionButton.maximize(
                            brightness: brightness,
                            onPressed: () => currentDesktopWindow()?.maximize(),
                          ),
                        WindowCaptionButton.close(
                          brightness: brightness,
                          onPressed: closeDesktopWindow,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Route transitions and composited background followers may transform
        // beyond their layout bounds. Keep them below the window chrome.
        Expanded(child: ClipRect(child: child)),
      ],
    );
  }
}

/// Wraps a header region so dragging it moves the window when content dragging
/// is enabled (e.g., hidden desktop title bar mode on pages without an AppBar).
class DesktopWindowDragArea extends StatelessWidget {
  const DesktopWindowDragArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!_DesktopTitleBarScope.contentDraggingOf(context)) return child;
    return DragToMoveArea(child: child);
  }
}

/// Place behind an AppBar's toolbar so only its unused area starts dragging.
class DesktopAppBarDragArea extends StatelessWidget {
  const DesktopAppBarDragArea({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaceTheme = AppSurfaceTheme.of(context);
    return AppSurfaceBackdrop(
      local: true,
      child: ColoredBox(
        color: surfaceTheme.chromeColor(theme.colorScheme.surface),
        child: const DesktopWindowDragArea(child: SizedBox.expand()),
      ),
    );
  }
}

class _DesktopTitleBarScope extends InheritedWidget {
  const _DesktopTitleBarScope({
    required this.contentDragging,
    required super.child,
  });

  final bool contentDragging;

  static bool contentDraggingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_DesktopTitleBarScope>()
          ?.contentDragging ??
      false;

  @override
  bool updateShouldNotify(_DesktopTitleBarScope oldWidget) =>
      contentDragging != oldWidget.contentDragging;
}
