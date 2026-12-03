import 'package:material_ui/material_ui.dart';

import '../controller.dart' as ctl;
import '../error_format.dart';
import '../rust_api.dart' as rust;
import '../controller_view_state.dart';
import '../widgets/active_listenable_builder.dart';
import '../widgets/app_background.dart';
import '../widgets/desktop_title_bar.dart';
import '../widgets/route_app_bar.dart';
import '../widgets/section_panel.dart';
import '../widgets/status_feedback.dart';

/// Standalone page for one-shot backend core actions: reload / restart /
/// upgrade / geo update and DNS / FakeIP cache flushes. Each runs against the
/// active backend with per-row busy state and a SnackBar result.
///
class CoreActionsScreen extends StatefulWidget {
  const CoreActionsScreen({
    super.key,
    required this.store,
    required this.session,
  });

  final ctl.ControllerStore store;
  final ControllerViewState session;

  @override
  State<CoreActionsScreen> createState() => _CoreActionsScreenState();
}

class _CoreActionsScreenState extends State<CoreActionsScreen> {
  String? _running;

  rust.BackendTarget? _target() {
    final c = widget.store.active;
    if (c == null) return null;
    return rust.backendTargetForController(c);
  }

  Future<void> _run(
    String id,
    String title,
    String successMsg,
    Future<void> Function(rust.BackendTarget target) action, {
    String? confirm,
    bool destructive = false,
  }) async {
    final target = _target();
    if (target == null) {
      _snack('请先在“后端”中添加一个后端');
      return;
    }
    if (confirm != null &&
        !await _confirm(title, confirm, destructive: destructive)) {
      return;
    }
    setState(() => _running = id);
    String? failure;
    try {
      await action(target);
    } catch (e) {
      failure = formatError(e, backendName: widget.store.active?.name);
    } finally {
      if (mounted) setState(() => _running = null);
    }
    _snack(failure == null ? successMsg : '失败:$failure');
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<bool> _confirm(
    String title,
    String msg, {
    bool destructive = false,
  }) async {
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton.tonal(
            style: destructive
                ? FilledButton.styleFrom(
                    foregroundColor: scheme.onErrorContainer,
                    backgroundColor: scheme.errorContainer,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: AppSurfaceTheme.of(context)
          .pageColor(scheme.surfaceContainerLowest),
      appBar: AppRouteAppBar(
        child: AppBar(
          leading: AppRouteAppBar.leadingOf(context),
          automaticallyImplyLeading: false,
          title: const Text('核心操作'),
          flexibleSpace: const DesktopAppBarDragArea(),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ActiveListenableBuilder(
          listenable: Listenable.merge([
            widget.session.supportsCoreManagement,
            widget.session.supportsCacheFlush,
            widget.session.supportsDnsFlush,
          ]),
          builder: (context, _) {
            final showManagement = widget.session.supportsCoreManagement.value;
            final surgeController =
                widget.store.active?.type == ctl.BackendType.surgeController;
            final showDns = widget.session.supportsDnsFlush.value;
            final showFakeip = widget.session.supportsCacheFlush.value;
            final managementActions = <Widget>[
              if (showManagement) ...[
                _action(
                  icon: Icons.refresh,
                  title: '重载配置',
                  subtitle: '重新加载当前配置文件',
                  id: 'reload',
                  success: '已重载配置',
                  run: (t) =>
                      rust.controllerReloadConfigs(target: t, force: false),
                ),
                if (!surgeController) ...[
                  _action(
                    icon: Icons.travel_explore,
                    title: '更新 GeoData',
                    subtitle: '刷新 GeoIP / GeoSite 数据库',
                    id: 'geo',
                    success: 'GeoData 已更新',
                    run: (t) => rust.controllerUpdateGeo(target: t),
                  ),
                  _action(
                    icon: Icons.restart_alt,
                    title: '重启核心',
                    subtitle: '重新启动后端核心',
                    id: 'restart',
                    success: '核心已重启',
                    run: (t) => rust.controllerRestartCore(target: t),
                    confirm: '确定重启核心？',
                    destructive: true,
                  ),
                  _action(
                    icon: Icons.upgrade,
                    title: '升级核心',
                    subtitle: '下载并替换核心二进制',
                    id: 'upgrade',
                    success: '核心升级已触发',
                    run: (t) =>
                        rust.controllerUpgradeCore(target: t, force: false),
                    confirm: '确定升级核心？这会下载并替换核心二进制。',
                    destructive: true,
                  ),
                ],
              ],
            ];
            final cacheActions = <Widget>[
              if (showDns)
                _action(
                  icon: Icons.dns_outlined,
                  title: '清空 DNS 缓存',
                  subtitle: '清除核心的 DNS 解析缓存',
                  id: 'dns',
                  success: '已清空 DNS 缓存',
                  run: (t) => rust.controllerFlushDns(target: t),
                ),
              if (showFakeip)
                _action(
                  icon: Icons.layers_clear_outlined,
                  title: '清空 FakeIP',
                  subtitle: '清除 FakeIP 映射池',
                  id: 'fakeip',
                  success: '已清空 FakeIP',
                  run: (t) => rust.controllerFlushFakeip(target: t),
                ),
            ];
            return AppBackdropGroup(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  16 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  MaxWidthContent(
                    maxWidth: 720,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (managementActions.isNotEmpty)
                          _actionSection(
                            title: '配置与核心',
                            icon: Icons.build_outlined,
                            actions: managementActions,
                          ),
                        if (managementActions.isNotEmpty &&
                            cacheActions.isNotEmpty)
                          const SizedBox(height: 16),
                        if (cacheActions.isNotEmpty)
                          _actionSection(
                            title: '缓存',
                            icon: Icons.cached,
                            actions: cacheActions,
                          ),
                        if (managementActions.isEmpty && cacheActions.isEmpty)
                          const SectionPanel(
                            groupBackdrop: true,
                            title: '不可用',
                            icon: Icons.info_outline,
                            child: AppEmptyState(
                              icon: Icons.build_outlined,
                              title: '当前后端不支持核心操作',
                              compact: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _actionSection({
    required String title,
    required IconData icon,
    required List<Widget> actions,
  }) {
    return SectionPanel(
      groupBackdrop: true,
      title: title,
      icon: icon,
      child: Column(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 64),
            actions[i],
          ],
        ],
      ),
    );
  }

  Widget _action({
    required IconData icon,
    required String title,
    required String subtitle,
    required String id,
    required String success,
    required Future<void> Function(rust.BackendTarget target) run,
    String? confirm,
    bool destructive = false,
  }) {
    final theme = Theme.of(context);
    final busy = _running == id;
    // Lock all rows while any action runs so two can't overlap.
    final enabled = _running == null;
    return ListTile(
      enabled: enabled,
      minTileHeight: 64,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: PanelIconChip(icon: icon),
      title: Text(title, style: theme.textTheme.titleMedium),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              Icons.chevron_right,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
      hoverColor: theme.colorScheme.primary.withValues(alpha: 0.06),
      onTap: enabled
          ? () => _run(
              id,
              title,
              success,
              run,
              confirm: confirm,
              destructive: destructive,
            )
          : null,
    );
  }
}
