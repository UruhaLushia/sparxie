import 'dart:collection';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart' as ctl;
import '../controller_view_state.dart';
import '../utils.dart';
import '../widgets/active_listenable_builder.dart';
import '../widgets/app_background.dart';
import '../widgets/backend_switcher.dart';
import '../widgets/desktop_title_bar.dart';
import '../widgets/page_body_transition.dart';
import '../widgets/route_app_bar.dart';
import '../widgets/section_panel.dart';
import '../widgets/status_feedback.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.store,
    required this.session,
  });

  final ctl.ControllerStore store;
  final ControllerViewState session;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // Traffic and memory streams emit once per second.
  static const _historyCapacity = 30;

  ctl.Controller? _activeKey;
  String? _error;
  var _active = true;

  final _SparkHistory _history = _SparkHistory(capacity: _historyCapacity);

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStore);
    widget.session.traffic.addListener(_onTraffic);
    widget.session.memory.addListener(_onMemory);
    widget.session.supportsMemory.addListener(_onSupportsMemory);
    widget.session.error.addListener(_onSessionError);
    widget.session.versionString.addListener(_onVersion);
    _bind();
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    widget.session.traffic.removeListener(_onTraffic);
    widget.session.memory.removeListener(_onMemory);
    widget.session.supportsMemory.removeListener(_onSupportsMemory);
    widget.session.error.removeListener(_onSessionError);
    widget.session.versionString.removeListener(_onVersion);
    _history.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = isRealtimeUiActive(context);
    if (_active == active) return;
    _active = active;
    if (active) _error = widget.session.error.value;
  }

  void _onVersion() {
    if (mounted && _active) setState(() {});
  }

  void _onStore() {
    if (!identical(widget.store.active, _activeKey)) _bind();
  }

  void _onTraffic() {
    final t = widget.session.traffic.value;
    _history.pushTraffic(_toDouble(t.up), _toDouble(t.down), notify: _active);
  }

  void _onMemory() {
    if (!widget.session.supportsMemory.value) return;
    _history.pushMemory(
      _toDouble(widget.session.memory.value.inuse),
      notify: _active,
    );
  }

  void _onSupportsMemory() {
    if (!widget.session.supportsMemory.value) {
      _history.clearMemory(notify: false);
    }
    if (mounted && _active) setState(() {});
  }

  void _onSessionError() {
    if (!mounted) return;
    _error = widget.session.error.value;
    if (_active) setState(() {});
  }

  void _bind() {
    _activeKey = widget.store.active;
    _history.reset(notify: false);
    _error = _activeKey == null ? '请先在“后端”中添加一个后端' : widget.session.error.value;
    if (mounted && _active) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaceTheme = AppSurfaceTheme.of(context);
    final core = widget.session.versionString.value;
    final showVersion = widget.store.active?.type != ctl.BackendType.surge;

    return Scaffold(
      backgroundColor: surfaceTheme.pageColor(scheme.surfaceContainerLowest),
      appBar: AppRouteAppBar(
        child: AppBar(
          leading: AppRouteAppBar.leadingOf(context),
          automaticallyImplyLeading: false,
          scrolledUnderElevation: 0,
          flexibleSpace: const DesktopAppBarDragArea(),
          title: Row(
            children: [
              Flexible(
                child: BackendSwitcher(
                  store: widget.store,
                  textStyle: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 10),
              ActiveValueListenableBuilder<bool>(
                valueListenable: widget.session.isStreaming,
                builder: (_, live, _) => AppLiveIndicator(live: live),
              ),
              if (showVersion && core.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  core,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
      body: AppPageBodyTransition(
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const maxContentWidth = 1040.0;
              final horizontalPadding = math.max(
                16.0,
                (constraints.maxWidth - maxContentWidth) / 2,
              );
              final contentWidth = math.min(
                constraints.maxWidth - 32.0,
                maxContentWidth,
              );
              final supportsMemory = widget.session.supportsMemory.value;
              final threeColumns = supportsMemory && contentWidth >= 860;
              final twoColumns = !threeColumns && contentWidth >= 600;
              return AppBackdropGroup(
                child: ListView(
                  addRepaintBoundaries: false,
                  addAutomaticKeepAlives: false,
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    16,
                    horizontalPadding,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (_error != null) ...[
                      AppErrorBanner(message: _error!),
                      const SizedBox(height: 16),
                    ],
                    if (threeColumns || twoColumns)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _uploadCard()),
                          const SizedBox(width: 12),
                          Expanded(child: _downloadCard()),
                          if (threeColumns) ...[
                            const SizedBox(width: 12),
                            Expanded(child: _memoryCard()),
                          ],
                        ],
                      )
                    else ...[
                      _uploadCard(),
                      const SizedBox(height: 12),
                      _downloadCard(),
                    ],
                    if (!threeColumns && supportsMemory) ...[
                      const SizedBox(height: 12),
                      _memoryCard(),
                    ],
                    const SizedBox(height: 12),
                    _connectionsCard(),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _uploadCard() {
    return ActiveValueListenableBuilder<int>(
      valueListenable: _history.trafficRevision,
      pauseWhileScrolling: true,
      builder: (context, _, _) {
        final t = widget.session.traffic.value;
        return _MetricChartCard(
          icon: Icons.arrow_upward_rounded,
          label: '上传',
          value: formatBytes(t.up),
          unit: '/s',
          footer: '总计 ${formatBytes(t.upTotal)}',
          samples: _history.upSamples,
          color: const Color(0xff60a5fa),
          formatY: (v) => '${formatBytes(BigInt.from(v.round()))}/s',
        );
      },
    );
  }

  Widget _downloadCard() {
    return ActiveValueListenableBuilder<int>(
      valueListenable: _history.trafficRevision,
      pauseWhileScrolling: true,
      builder: (context, _, _) {
        final t = widget.session.traffic.value;
        return _MetricChartCard(
          icon: Icons.arrow_downward_rounded,
          label: '下载',
          value: formatBytes(t.down),
          unit: '/s',
          footer: '总计 ${formatBytes(t.downTotal)}',
          samples: _history.downSamples,
          color: const Color(0xffa78bfa),
          formatY: (v) => '${formatBytes(BigInt.from(v.round()))}/s',
        );
      },
    );
  }

  Widget _connectionsCard() {
    return ActiveValueListenableSelector<ConnectionsTotals, (int, int, int)>(
      valueListenable: widget.session.connectionsTotals,
      pauseWhileScrolling: true,
      selector: (totals) =>
          (totals.connectionsIn, totals.connectionsOut, totals.count),
      builder: (context, totals, _) => _ConnectionsSummaryCard(
        inbound: totals.$1,
        outbound: totals.$2,
        activeCount: totals.$3,
      ),
    );
  }

  Widget _memoryCard() {
    return ActiveValueListenableBuilder<int>(
      valueListenable: _history.memoryRevision,
      pauseWhileScrolling: true,
      builder: (context, _, _) {
        final mem = widget.session.memory.value;
        final limit = mem.oslimit > BigInt.zero
            ? '上限 ${formatBytes(mem.oslimit)}'
            : null;
        final footer = [
          ?limit,
          if (mem.goroutines > 0) '协程 ${mem.goroutines}',
        ].join(' · ');
        return _MetricChartCard(
          icon: Icons.memory_outlined,
          label: '内存',
          value: formatBytes(mem.inuse),
          unit: '',
          footer: footer.isEmpty ? '当前使用' : footer,
          samples: _history.memorySamples,
          color: const Color(0xfff59e0b),
          formatY: (v) => formatBytes(BigInt.from(v.round())),
        );
      },
    );
  }

  static double _toDouble(BigInt v) {
    if (v.bitLength > 53) return v.toDouble();
    return v.toInt().toDouble();
  }
}

class _ConnectionsSummaryCard extends StatelessWidget {
  const _ConnectionsSummaryCard({
    required this.inbound,
    required this.outbound,
    required this.activeCount,
  });

  final int inbound;
  final int outbound;
  final int activeCount;

  static const _accentColor = Color(0xff10b981);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final hasBreakdown = inbound > 0 || outbound > 0;

    return AppPanelSurface(
      groupBackdrop: true,
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.hub_outlined,
                  size: 18,
                  color: _accentColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '连接',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasBreakdown ? '入站 / 出站' : '活跃连接',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: hasBreakdown
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ConnectionStatItem(
                                label: '入站',
                                value: '$inbound',
                              ),
                              Container(
                                width: 1,
                                height: 28,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                              _ConnectionStatItem(
                                label: '出站',
                                value: '$outbound',
                              ),
                            ],
                          )
                        : Text(
                            '$activeCount',
                            maxLines: 1,
                            style: textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.0,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionStatItem extends StatelessWidget {
  const _ConnectionStatItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.0,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }
}

/// Trend-chart metric card with a compact header and peak summary.
class _MetricChartCard extends StatelessWidget {
  const _MetricChartCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.samples,
    required this.color,
    required this.formatY,
    this.footer,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final String? footer;
  final List<double> samples;
  final Color color;
  final String Function(double) formatY;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final chartMax = _maxOf(samples);
    final peak = chartMax > 0 ? formatY(chartMax) : null;
    final chartBackground = Color.alphaBlend(
      color.withValues(alpha: 0.025),
      scheme.surfaceContainerHigh,
    );

    return AppPanelSurface(
      groupBackdrop: true,
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 18, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Flexible(
                              child: Text(
                                value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.0,
                                  fontFeatures: kTabularFigures,
                                ),
                              ),
                            ),
                            if (unit.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  unit,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                    height: 1.0,
                                    fontFeatures: kTabularFigures,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                height: 78,
                decoration: BoxDecoration(
                  color: chartBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: _MetricLineChart(
                  samples: samples,
                  maxValue: chartMax,
                  color: color,
                  gridColor: scheme.outlineVariant.withValues(alpha: 0.24),
                  pointBorderColor: chartBackground,
                  formatY: formatY,
                ),
              ),
              if (footer != null || peak != null) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 26),
                  child: Row(
                    children: [
                      if (footer != null)
                        Expanded(
                          child: Text(
                            footer!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        )
                      else
                        const Spacer(),
                      if (peak != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _MetricPill(text: '峰值 $peak', color: color),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static double _maxOf(List<double> s) {
    if (s.isEmpty) return 0;
    var m = 0.0;
    for (final v in s) {
      if (v > m) m = v;
    }
    return m;
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
          fontFeatures: kTabularFigures,
        ),
      ),
    );
  }
}

class _MetricLineChart extends StatelessWidget {
  const _MetricLineChart({
    required this.samples,
    required this.maxValue,
    required this.color,
    required this.gridColor,
    required this.pointBorderColor,
    required this.formatY,
  });

  final List<double> samples;
  final double maxValue;
  final Color color;
  final Color gridColor;
  final Color pointBorderColor;
  final String Function(double) formatY;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxX = samples.length <= 1 ? 1.0 : (samples.length - 1).toDouble();
    final maxY = maxValue > 0 ? maxValue * 1.12 : 1.0;
    final spots = [
      for (var i = 0; i < samples.length; i++)
        FlSpot(samples.length == 1 ? 0.5 : i.toDouble(), samples[i]),
    ];
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: maxX,
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.all(),
        borderData: FlBorderData(show: false),
        titlesData: const FlTitlesData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: maxY / 3,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: gridColor, strokeWidth: 0.7),
        ),
        lineTouchData: LineTouchData(
          enabled: spots.isNotEmpty,
          touchSpotThreshold: 18,
          getTouchedSpotIndicator: (_, indexes) => [
            for (final _ in indexes)
              TouchedSpotIndicatorData(
                FlLine(color: color.withValues(alpha: 0.28), strokeWidth: 1),
                FlDotData(
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                    radius: 4,
                    color: color,
                    strokeWidth: 1.5,
                    strokeColor: pointBorderColor,
                  ),
                ),
              ),
          ],
          touchTooltipData: LineTouchTooltipData(
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 5,
            ),
            tooltipMargin: 6,
            tooltipBorderRadius: BorderRadius.circular(8),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => scheme.inverseSurface,
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  formatY(spot.y),
                  TextStyle(
                    color: scheme.onInverseSurface,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: spots.isEmpty
            ? const []
            : [
                LineChartBarData(
                  spots: spots,
                  color: color,
                  barWidth: 2,
                  isCurved: true,
                  curveSmoothness: 0.22,
                  preventCurveOverShooting: true,
                  isStrokeCapRound: true,
                  isStrokeJoinRound: true,
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        color.withValues(alpha: 0.2),
                        color.withValues(alpha: 0.015),
                      ],
                    ),
                  ),
                  dotData: FlDotData(
                    checkToShowDot: (spot, _) => spot.x == spots.last.x,
                    getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                      radius: 3,
                      color: color,
                      strokeWidth: 1.2,
                      strokeColor: pointBorderColor,
                    ),
                  ),
                ),
              ],
      ),
      duration: Duration.zero,
    );
  }
}

/// Ring-buffer-backed sample history. Traffic and memory revisions are kept
/// separate so one telemetry stream does not rebuild every dashboard card.
class _SparkHistory {
  _SparkHistory({required this.capacity});
  final int capacity;
  final List<double> _up = [];
  final List<double> _down = [];
  final List<double> _mem = [];
  late final List<double> upSamples = UnmodifiableListView(_up);
  late final List<double> downSamples = UnmodifiableListView(_down);
  late final List<double> memorySamples = UnmodifiableListView(_mem);
  final trafficRevision = ValueNotifier(0);
  final memoryRevision = ValueNotifier(0);

  void pushTraffic(double up, double down, {bool notify = true}) {
    _push(_up, up);
    _push(_down, down);
    if (notify) trafficRevision.value += 1;
  }

  void pushMemory(double inuse, {bool notify = true}) {
    _push(_mem, inuse);
    if (notify) memoryRevision.value += 1;
  }

  void clearMemory({bool notify = true}) {
    if (_mem.isEmpty) return;
    _mem.clear();
    if (notify) memoryRevision.value += 1;
  }

  void reset({bool notify = true}) {
    final hadTraffic = _up.isNotEmpty || _down.isNotEmpty;
    final hadMemory = _mem.isNotEmpty;
    if (!hadTraffic && !hadMemory) return;
    _up.clear();
    _down.clear();
    _mem.clear();
    if (notify && hadTraffic) trafficRevision.value += 1;
    if (notify && hadMemory) memoryRevision.value += 1;
  }

  void _push(List<double> series, double value) {
    series.add(value);
    if (series.length > capacity) series.removeAt(0);
  }

  void dispose() {
    trafficRevision.dispose();
    memoryRevision.dispose();
  }
}
