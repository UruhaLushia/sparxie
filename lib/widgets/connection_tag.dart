import 'package:material_ui/material_ui.dart';

import 'status_feedback.dart';

/// Variant of the chip-style label used by the connection list.
/// `dot` adds a leading colored dot for the protocol/status chip.
enum ConnectionTagVariant { solid, bordered, dot }

class ConnectionTag extends StatelessWidget {
  const ConnectionTag({
    super.key,
    required this.label,
    this.variant = ConnectionTagVariant.solid,
    this.color,
  });

  final String label;
  final ConnectionTagVariant variant;

  /// Highlight color for `dot` and `bordered` variants. Falls back to the
  /// theme's secondary container.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = color ?? scheme.secondary;
    final baseStyle = theme.textTheme.labelSmall?.copyWith(
      height: 1.1,
      fontFeatures: kTabularFigures,
    );
    final (background, borderColor, foreground) = switch (variant) {
      ConnectionTagVariant.solid => (
        scheme.secondaryContainer.withValues(alpha: 0.6),
        null,
        scheme.onSecondaryContainer,
      ),
      ConnectionTagVariant.bordered => (
        null,
        scheme.outlineVariant,
        scheme.onSurfaceVariant,
      ),
      ConnectionTagVariant.dot => (null, accent, accent),
    };
    final text = Text(label, style: baseStyle?.copyWith(color: foreground));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor, width: 1),
      ),
      child: variant == ConnectionTagVariant.dot
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: foreground,
                    shape: BoxShape.circle,
                  ),
                ),
                text,
              ],
            )
          : text,
    );
  }
}
