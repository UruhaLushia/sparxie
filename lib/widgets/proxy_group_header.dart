import 'package:material_ui/material_ui.dart';

import '../gamepad_navigation.dart';
import '../controller_view_state.dart';
import 'active_listenable_builder.dart';
import 'app_background.dart';
import 'compact_controls.dart';
import 'pressable_scale.dart';
import 'proxy_avatar.dart';
import 'status_feedback.dart';
import 'transient_animation.dart';

class ProxyGroupHeader extends StatelessWidget {
  const ProxyGroupHeader({
    super.key,
    required this.group,
    required this.showIcon,
    required this.testing,
    required this.expanded,
    required this.searchOpen,
    required this.searchController,
    required this.onToggle,
    required this.onTest,
    required this.onToggleSearch,
    required this.onSearchChanged,
    required this.onLocate,
  });

  static const double cardHeight = 52;
  static const transitionDuration = Duration(milliseconds: 300);

  static double extentFor({
    required bool searchOpen,
    double searchFieldHeight = 40,
  }) => cardHeight + 8 + (searchOpen ? searchFieldHeight + 6 : 0);

  final ProxyGroup group;
  final bool showIcon;
  final bool testing;
  final bool expanded;
  final bool searchOpen;
  final TextEditingController? searchController;
  final VoidCallback onToggle;
  final VoidCallback onTest;
  final VoidCallback onToggleSearch;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaceTheme = AppSurfaceTheme.of(context);
    const radius = BorderRadius.all(Radius.circular(14));
    return ColoredBox(
      color: surfaceTheme.pageColor(scheme.surfaceContainerLowest),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppFocusHighlight(
              borderRadius: radius,
              child: PressableScale(
                child: SizedBox(
                  height: cardHeight,
                  child: AppSurfaceBackdrop(
                    borderRadius: radius,
                    grouped: true,
                    child: Material(
                      color: surfaceTheme.surfaceColor(
                        scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                        0.04,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: radius,
                        side: surfaceTheme.outlineSide(
                          scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        borderRadius: radius,
                        onTap: onToggle,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
                          child: Row(
                            children: [
                              if (showIcon) ...[
                                ProxyAvatar(name: group.name, icon: group.icon),
                                const SizedBox(width: 10),
                              ],
                              Expanded(child: _title(context, scheme)),
                              IconButton(
                                tooltip: '搜索节点',
                                visualDensity: VisualDensity.compact,
                                onPressed: onToggleSearch,
                                icon: Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                  color: searchOpen ? scheme.primary : null,
                                ),
                              ),
                              IconButton(
                                tooltip: '定位当前节点',
                                visualDensity: VisualDensity.compact,
                                onPressed: onLocate,
                                icon: const Icon(
                                  Icons.my_location_rounded,
                                  size: 18,
                                ),
                              ),
                              IconButton(
                                tooltip: '组内延迟测试',
                                visualDensity: VisualDensity.compact,
                                onPressed: testing ? null : onTest,
                                icon: testing
                                    ? const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.speed_rounded, size: 20),
                              ),
                              TransientAnimatedRotation(
                                turns: expanded ? 0.5 : 0,
                                duration: transitionDuration,
                                curve: Curves.easeInOutCubic,
                                child: Icon(
                                  Icons.expand_more,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (searchOpen)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: AppSurfaceBackdrop(
                  borderRadius: CompactControlTheme.textFieldOf(context)
                      .borderRadius,
                  child: CompactSearchField(
                    controller: searchController,
                    hintText: '搜索组内节点',
                    autofocus: true,
                    onChanged: onSearchChanged,
                    onClear: () {
                      searchController?.clear();
                      onSearchChanged('');
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _title(BuildContext context, ColorScheme scheme) {
    return ActiveValueListenableBuilder<String>(
      valueListenable: group.now,
      builder: (_, now, _) {
        final displayNow = group.hidesExactNow
            ? '*'
            : (now.isEmpty ? '-' : now);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              group.name,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 0.5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.8),
                    ),
                  ),
                  child: Text(
                    group.type,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 10,
                      height: 1.4,
                    ),
                  ),
                ),
                if (group.memberCount > 0) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${group.memberCount}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontSize: 10,
                        height: 1.4,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    displayNow,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
