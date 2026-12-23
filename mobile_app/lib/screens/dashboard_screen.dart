import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../models/app_settings.dart';
import '../models/process_info.dart';
import '../models/stats_history.dart';
import '../widgets/glass_card.dart';

enum ChartType { donut, bars, lines, area, gauge }

const _chartLabels = {
  ChartType.donut: 'Pastel / Dona',
  ChartType.bars: 'Barras / Torres',
  ChartType.lines: 'Líneas en tiempo real',
  ChartType.area: 'Área rellena',
  ChartType.gauge: 'Medidor radial',
};

const _diskColor = Color(0xFFA78BFA);
const _pingGreen = Color(0xFF34D399);
const _pingAmber = Color(0xFFFFCF5B);
const _pingRed = Color(0xFFFF5B7F);

String formatRam(double mb) =>
    mb >= 1024 ? '${(mb / 1024).toStringAsFixed(2)} GB' : '${mb.round()} MB';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.stream,
    required this.status,
    this.connectionError,
    this.widgets = const DashboardWidgets(),
    this.loadProcesses,
    super.key,
  });

  final Stream<Map<String, dynamic>>? stream;
  final String status;
  final String? connectionError;
  final DashboardWidgets widgets;
  final Future<List<ProcessInfo>> Function()? loadProcesses;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _history = StatsHistory(maxPoints: 60);
  Stream<Map<String, dynamic>>? _historyStream;
  Stream<Map<String, dynamic>>? _source;
  ChartType _chartType = ChartType.donut;

  List<ProcessInfo> _processes = const [];
  String? _processesError;
  bool _loadingProcesses = false;
  Timer? _processesTimer;

  double _number(dynamic value) => value is num ? value.toDouble() : 0;

  @override
  void initState() {
    super.initState();
    _source = widget.stream;
    _historyStream = _trackHistory(widget.stream);
    _startProcessesPolling();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.stream, widget.stream)) {
      if (widget.stream != null && !identical(widget.stream, _source)) {
        _source = widget.stream;
        _history.clear();
      }
      _historyStream = _trackHistory(widget.stream);
      _startProcessesPolling();
    }
  }

  void _startProcessesPolling() {
    _processesTimer?.cancel();
    _processesTimer = null;
    if (widget.loadProcesses == null || widget.stream == null) return;
    _loadProcesses();
    _processesTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadProcesses(),
    );
  }

  Future<void> _loadProcesses() async {
    final load = widget.loadProcesses;
    if (load == null || _loadingProcesses) return;
    _loadingProcesses = true;
    try {
      final processes = await load();
      if (!mounted) return;
      setState(() {
        _processes = processes;
        _processesError = null;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _processesError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _processesError = error.message);
    } finally {
      _loadingProcesses = false;
    }
  }

  Stream<Map<String, dynamic>>? _trackHistory(
    Stream<Map<String, dynamic>>? source,
  ) {
    if (source == null) return null;
    return source.map((stats) {
      final ram = stats['ram'];
      final disk = stats['disco'];
      _history.add(
        cpu: _number(stats['cpu']),
        ram: _number(ram is Map ? ram['porcentaje'] : null),
        disk: _number(disk is Map ? disk['porcentaje'] : null),
      );
      return stats;
    });
  }

  @override
  void dispose() {
    _processesTimer?.cancel();
    super.dispose();
  }

  double _percent(Map<String, dynamic> source, String key) {
    final value = source[key];
    return _number(value is Map ? value['porcentaje'] : null);
  }

  int? _pingMs(Map<String, dynamic>? stats) {
    final value = stats?['ping_ms'];
    return value is num ? value.round() : null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      stream: _historyStream,
      builder: (context, snapshot) {
        final stats = snapshot.data;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _DashboardHeader(
              status: widget.status,
              pingMs: _pingMs(stats),
              pingError: stats?['ping_error']?.toString(),
              showPing: widget.widgets.showPing,
            ),
            const SizedBox(height: 16),
            if (_historyStream == null)
              _EmptyStats(
                message: widget.status == 'Conectando...'
                    ? 'Conectando al PC...'
                    : widget.connectionError ??
                          'Conéctate al PC para ver sus métricas.',
                isError: widget.connectionError != null,
              )
            else if (snapshot.hasError)
              _EmptyStats(message: '${snapshot.error}', isError: true)
            else if (stats == null)
              const _EmptyStats(message: 'Esperando datos del PC...')
            else ...[
              _metricsGrid(stats),
              const SizedBox(height: 16),
              _chartCard(stats),
              if (widget.loadProcesses != null) ...[
                const SizedBox(height: 16),
                _ProcessesCard(
                  processes: _processes,
                  error: _processesError,
                  loading: _loadingProcesses,
                  onRefresh: _loadProcesses,
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _metricsGrid(Map<String, dynamic> stats) {
    final ram = stats['ram'] is Map
        ? Map<String, dynamic>.from(stats['ram'] as Map)
        : <String, dynamic>{};
    final disk = stats['disco'] is Map
        ? Map<String, dynamic>.from(stats['disco'] as Map)
        : <String, dynamic>{};
    final scheme = Theme.of(context).colorScheme;
    final cards = <Widget>[
      if (widget.widgets.showCpu)
        _MetricCard(
          title: 'CPU',
          icon: Icons.memory,
          color: scheme.primary,
          percentage: _number(stats['cpu']),
        ),
      if (widget.widgets.showRam)
        _MetricCard(
          title: 'RAM',
          icon: Icons.storage,
          color: scheme.tertiary,
          percentage: _number(ram['porcentaje']),
          details:
              '${_number(ram['usada_gb']).toStringAsFixed(1)} / ${_number(ram['total_gb']).toStringAsFixed(1)} GB',
        ),
      if (widget.widgets.showDisk)
        _MetricCard(
          title: 'Disco',
          icon: Icons.disc_full,
          color: _diskColor,
          percentage: _number(disk['porcentaje']),
          details:
              '${_number(disk['usado_gb']).toStringAsFixed(0)} / ${_number(disk['total_gb']).toStringAsFixed(0)} GB',
        ),
      if (widget.widgets.showThreads)
        _MetricCard(
          title: 'Hilos',
          icon: Icons.account_tree,
          color: const Color(0xFF70DAFF),
          count: _number(stats['hilos_activos']),
          details: 'activos',
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return GridView.count(
      crossAxisCount: MediaQuery.sizeOf(context).width >= 600 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.25,
      children: cards,
    );
  }

  Widget _chartCard(Map<String, dynamic> stats) {
    final scheme = Theme.of(context).colorScheme;
    final cpu = _number(stats['cpu']).clamp(0, 100).toDouble();
    final ram = _percent(stats, 'ram').clamp(0, 100).toDouble();
    final disk = _percent(stats, 'disco').clamp(0, 100).toDouble();
    final threads = _number(stats['hilos_activos']).round();
    final stage = <Widget>[
      if (widget.widgets.showCpu || widget.widgets.showRam)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1).animate(animation),
              child: child,
            ),
          ),
          child: SizedBox(
            key: ValueKey<ChartType>(_chartType),
            height: 178,
            child: _chartStage(cpu: cpu, ram: ram, disk: disk, scheme: scheme),
          ),
        )
      else
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Activa CPU o RAM para ver la gráfica en vivo.'),
        ),
    ];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Gráfica en vivo',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text('Hilos · $threads'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Elige cómo visualizar las métricas. Los datos llegan cada segundo.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          SegmentedButton<ChartType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ChartType.donut,
                icon: Icon(Icons.pie_chart_outline),
                tooltip: 'Pastel / Dona',
              ),
              ButtonSegment(
                value: ChartType.bars,
                icon: Icon(Icons.bar_chart),
                tooltip: 'Barras / Torres',
              ),
              ButtonSegment(
                value: ChartType.lines,
                icon: Icon(Icons.show_chart),
                tooltip: 'Líneas en tiempo real',
              ),
              ButtonSegment(
                value: ChartType.area,
                icon: Icon(Icons.area_chart),
                tooltip: 'Área rellena',
              ),
              ButtonSegment(
                value: ChartType.gauge,
                icon: Icon(Icons.speed),
                tooltip: 'Medidor radial',
              ),
            ],
            selected: {_chartType},
            onSelectionChanged: (selection) =>
                setState(() => _chartType = selection.first),
          ),
          const SizedBox(height: 6),
          Text(
            _chartLabels[_chartType]!,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 10),
          ...stage,
        ],
      ),
    );
  }

  Widget _chartStage({
    required double cpu,
    required double ram,
    required double disk,
    required ColorScheme scheme,
  }) {
    final metrics = [
      (label: 'CPU', value: cpu, color: scheme.primary),
      (label: 'RAM', value: ram, color: scheme.tertiary),
      (label: 'Disco', value: disk, color: _diskColor),
    ];
    switch (_chartType) {
      case ChartType.donut:
        return _DonutRow(metrics: metrics);
      case ChartType.bars:
        return _BarsChart(metrics: metrics);
      case ChartType.lines:
        return _TrendsChart(
          points: _history.points,
          filled: false,
          scheme: scheme,
        );
      case ChartType.area:
        return _TrendsChart(
          points: _history.points,
          filled: true,
          scheme: scheme,
        );
      case ChartType.gauge:
        return _GaugeChart(value: cpu, scheme: scheme);
    }
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.status,
    required this.pingMs,
    required this.pingError,
    required this.showPing,
  });

  final String status;
  final int? pingMs;
  final String? pingError;
  final bool showPing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Panel principal',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 2),
              Text(
                'Estado del PC · $status',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        if (showPing) _PingChip(ms: pingMs, error: pingError),
      ],
    );
  }
}

class _PingChip extends StatelessWidget {
  const _PingChip({this.ms, this.error});

  final int? ms;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color color;
    final String text;
    if (ms != null) {
      color = ms! < 50
          ? _pingGreen
          : ms! <= 120
          ? _pingAmber
          : _pingRed;
      text = '$ms ms';
    } else {
      color = scheme.onSurfaceVariant;
      text = error != null ? 'Sin conexión' : '-- ms';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.25),
            blurRadius: 12,
            spreadRadius: -2,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: color, blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedValue extends StatelessWidget {
  const _AnimatedValue({
    required this.value,
    required this.format,
    this.style,
    this.color,
  });

  final double value;
  final String Function(double) format;
  final TextStyle? style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) => Text(
        format(animated),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (style ?? Theme.of(context).textTheme.headlineSmall)?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.icon,
    required this.color,
    this.percentage,
    this.count,
    this.details,
  });

  final String title;
  final IconData icon;
  final Color color;
  final double? percentage;
  final double? count;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      accent: color,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          if (percentage != null)
            _AnimatedValue(
              value: percentage!,
              format: (value) => '${value.toStringAsFixed(1)}%',
              color: color,
            )
          else
            _AnimatedValue(
              value: count ?? 0,
              format: (value) => value.round().toString(),
              color: color,
              style: theme.textTheme.headlineSmall,
            ),
          if (percentage != null)
            TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: 0,
                end: (percentage! / 100).clamp(0, 1),
              ),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                borderRadius: BorderRadius.circular(6),
                color: color,
                backgroundColor: color.withValues(alpha: 0.16),
              ),
            ),
          if (details != null)
            Text(
              details!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

typedef _Metric = ({String label, double value, Color color});

class _DonutRow extends StatelessWidget {
  const _DonutRow({required this.metrics});

  final List<_Metric> metrics;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final metric in metrics)
          _Donut(value: metric.value, label: metric.label, color: metric.color),
      ],
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({required this.value, required this.label, required this.color});

  final double value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: value.clamp(0, 100)),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (context, animated, _) => SizedBox(
            width: 88,
            height: 88,
            child: CustomPaint(
              painter: _DonutPainter(
                value: animated,
                color: color,
                track: scheme.onSurface.withValues(alpha: 0.12),
              ),
              child: Center(
                child: Text(
                  '${animated.round()}%',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.13;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.width - stroke) / 2,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, base);
    final progress = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      (value.clamp(0, 100) / 100) * math.pi * 2,
      false,
      progress,
    );
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

class _BarsChart extends StatelessWidget {
  const _BarsChart({required this.metrics});

  final List<_Metric> metrics;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final metric in metrics)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                      begin: 0,
                      end: metric.value.clamp(0, 100),
                    ),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => Text(
                      '${value.round()}%',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: metric.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Container(
                      width: 34,
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.bottomCenter,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0,
                          end: (metric.value.clamp(0, 100)) / 100,
                        ),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => FractionallySizedBox(
                          heightFactor: value,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  metric.color,
                                  metric.color.withValues(alpha: 0.45),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: metric.color.withValues(alpha: 0.4),
                                  blurRadius: 12,
                                  spreadRadius: -2,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    metric.label,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _TrendsChart extends StatelessWidget {
  const _TrendsChart({
    required this.points,
    required this.filled,
    required this.scheme,
  });

  final List<StatsPoint> points;
  final bool filled;
  final ColorScheme scheme;

  List<FlSpot> _spots(double Function(StatsPoint) pick) => [
    for (var index = 0; index < points.length; index++)
      FlSpot(index.toDouble(), pick(points[index]).clamp(0, 100).toDouble()),
  ];

  LineChartBarData _bar(
    double Function(StatsPoint) pick,
    Color color, {
    bool area = false,
  }) {
    return LineChartBarData(
      spots: _spots(pick),
      isCurved: true,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 2.4,
      dotData: const FlDotData(show: false),
      belowBarData: area
          ? BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.45),
                  color.withValues(alpha: 0.02),
                ],
              ),
            )
          : BarAreaData(show: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return const Center(child: Text('Recopilando muestras...'));
    }
    return Column(
      children: [
        Expanded(
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: (points.length - 1).toDouble(),
              minY: 0,
              maxY: 100,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: 25,
                getDrawingHorizontalLine: (value) => FlLine(
                  color: scheme.onSurface.withValues(alpha: 0.08),
                  strokeWidth: 1,
                ),
              ),
              titlesData: const FlTitlesData(show: false),
              borderData: FlBorderData(show: false),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                _bar((point) => point.cpu, scheme.primary, area: filled),
                _bar((point) => point.ram, scheme.tertiary),
                _bar((point) => point.disk, _diskColor),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          children: [
            _Legend(color: scheme.primary, label: 'CPU'),
            _Legend(color: scheme.tertiary, label: 'RAM'),
            const _Legend(color: _diskColor, label: 'Disco'),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _GaugeChart extends StatelessWidget {
  const _GaugeChart({required this.value, required this.scheme});

  final double value;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0, 100).toDouble();
    final color = clamped < 50
        ? scheme.primary
        : clamped <= 80
        ? _pingAmber
        : _pingRed;
    return Column(
      children: [
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: clamped),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, animated, _) => Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GaugePainter(
                      value: animated,
                      color: color,
                      track: scheme.onSurface.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, -0.05),
                  child: Text(
                    '${animated.round()}%',
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(color: color, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text('Uso de CPU', style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final center = Offset(size.width / 2, size.height * 0.88);
    final radius = math.min(size.width / 2, size.height * 0.88) - stroke;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, math.pi, math.pi, false, base);
    final progress = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      rect,
      math.pi,
      math.pi * (value.clamp(0, 100) / 100),
      false,
      progress,
    );
    final angle = math.pi + math.pi * (value.clamp(0, 100) / 100);
    final needleEnd =
        center + Offset(math.cos(angle), math.sin(angle)) * (radius - 8);
    final needle = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, needleEnd, needle);
    canvas.drawCircle(center, 7, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.value != value || old.color != color || old.track != track;
}

class _ProcessesCard extends StatelessWidget {
  const _ProcessesCard({
    required this.processes,
    required this.error,
    required this.loading,
    required this.onRefresh,
  });

  final List<ProcessInfo> processes;
  final String? error;
  final bool loading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxCpu = processes.isEmpty
        ? 1.0
        : processes.map((p) => p.cpu).reduce(math.max).clamp(1, 100).toDouble();
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Consumo por aplicación',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: onRefresh,
                  tooltip: 'Actualizar',
                  icon: const Icon(Icons.refresh, size: 20),
                ),
            ],
          ),
          Text(
            'Procesos que más CPU y RAM consumen en el PC.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          if (error != null)
            Text(error!, style: TextStyle(color: theme.colorScheme.error))
          else if (processes.isEmpty)
            Text(
              'Sin datos de procesos todavía.',
              style: theme.textTheme.bodySmall,
            )
          else
            for (final process in processes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ProcessRow(
                  process: process,
                  fraction: (process.cpu / maxCpu).clamp(0, 1).toDouble(),
                  color: theme.colorScheme.primary,
                ),
              ),
        ],
      ),
    );
  }
}

class _ProcessRow extends StatelessWidget {
  const _ProcessRow({
    required this.process,
    required this.fraction,
    required this.color,
  });

  final ProcessInfo process;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                child: Container(color: color.withValues(alpha: 0.16)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    process.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${process.cpu.toStringAsFixed(1)}%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 62,
                  child: Text(
                    formatRam(process.ramMb),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStats extends StatelessWidget {
  const _EmptyStats({
    this.message = 'Conéctate al PC para ver sus métricas.',
    this.isError = false,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      accent: isError ? theme.colorScheme.error : null,
      child: Column(
        children: [
          if (isError)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Icon(
                Icons.error_outline,
                color: theme.colorScheme.error,
                size: 32,
              ),
            ),
          Text(
            message,
            textAlign: TextAlign.center,
            style: isError ? TextStyle(color: theme.colorScheme.error) : null,
          ),
        ],
      ),
    );
  }
}
