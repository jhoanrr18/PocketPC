import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../models/stats_history.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.stream,
    required this.status,
    this.widgets = const DashboardWidgets(),
    super.key,
  });

  final Stream<Map<String, dynamic>>? stream;
  final String status;
  final DashboardWidgets widgets;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _history = StatsHistory(maxPoints: 60);
  Stream<Map<String, dynamic>>? _historyStream;

  double _number(dynamic value) => value is num ? value.toDouble() : 0;

  @override
  void initState() {
    super.initState();
    _historyStream = _trackHistory(widget.stream);
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.stream, widget.stream)) {
      _history.clear();
      _historyStream = _trackHistory(widget.stream);
    }
  }

  Stream<Map<String, dynamic>>? _trackHistory(
    Stream<Map<String, dynamic>>? source,
  ) {
    if (source == null) return null;
    return source.map((stats) {
      final ram = stats['ram'];
      _history.add(
        cpu: _number(stats['cpu']),
        ram: _number(ram is Map ? ram['porcentaje'] : null),
      );
      return stats;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Estado del PC · ${widget.status}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (_historyStream == null)
          const _EmptyStats()
        else
          StreamBuilder<Map<String, dynamic>>(
            stream: _historyStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _EmptyStats(
                  message: 'Error al recibir métricas: ${snapshot.error}',
                );
              }
              final stats = snapshot.data;
              if (stats == null) {
                return const _EmptyStats(message: 'Esperando datos del PC...');
              }
              final ram = stats['ram'] is Map
                  ? Map<String, dynamic>.from(stats['ram'] as Map)
                  : <String, dynamic>{};
              final disk = stats['disco'] is Map
                  ? Map<String, dynamic>.from(stats['disco'] as Map)
                  : <String, dynamic>{};
              final metricCards = <Widget>[
                if (widget.widgets.showCpu)
                  _MetricCard(
                    title: 'CPU',
                    icon: Icons.memory,
                    percentage: _number(stats['cpu']),
                  ),
                if (widget.widgets.showRam)
                  _MetricCard(
                    title: 'RAM',
                    icon: Icons.storage,
                    percentage: _number(ram['porcentaje']),
                    details:
                        '${_number(ram['usada_gb']).toStringAsFixed(2)} / ${_number(ram['total_gb']).toStringAsFixed(2)} GB',
                  ),
                if (widget.widgets.showThreads)
                  _MetricCard(
                    title: 'Hilos',
                    icon: Icons.account_tree,
                    details: '${stats['hilos_activos'] ?? '--'} activos',
                  ),
                if (widget.widgets.showDisk)
                  _MetricCard(
                    title: 'Disco',
                    icon: Icons.disc_full,
                    percentage: _number(disk['porcentaje']),
                    details:
                        '${_number(disk['usado_gb']).toStringAsFixed(2)} / ${_number(disk['total_gb']).toStringAsFixed(2)} GB',
                  ),
                if (widget.widgets.showPing)
                  _MetricCard(
                    title: 'Ping',
                    icon: Icons.network_ping,
                    details: stats['ping_ms'] is num
                        ? '${stats['ping_ms']} ms'
                        : stats['ping_error']?.toString() ?? 'Midiendo...',
                  ),
              ];
              return Column(
                children: [
                  if (metricCards.isNotEmpty)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 900
                            ? 4
                            : constraints.maxWidth >= 600
                            ? 3
                            : 2;
                        return GridView.count(
                          crossAxisCount: columns,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.55,
                          children: metricCards,
                        );
                      },
                    ),
                  if (widget.widgets.showCpu || widget.widgets.showRam) ...[
                    const SizedBox(height: 20),
                    _HistoryChart(
                      points: _history.points,
                      showCpu: widget.widgets.showCpu,
                      showRam: widget.widgets.showRam,
                    ),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }
}

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({
    required this.points,
    required this.showCpu,
    required this.showRam,
  });

  final List<StatsPoint> points;
  final bool showCpu;
  final bool showRam;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CPU y RAM · últimos 60 segundos',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            if (points.length < 2)
              const SizedBox(
                height: 180,
                child: Center(child: Text('Recopilando muestras...')),
              )
            else
              SizedBox(
                height: 180,
                child: LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: (points.length - 1).toDouble(),
                    minY: 0,
                    maxY: 100,
                    gridData: const FlGridData(
                      show: true,
                      drawVerticalLine: false,
                    ),
                    titlesData: const FlTitlesData(show: false),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      if (showCpu)
                        _line(points, (point) => point.cpu, Colors.blueAccent),
                      if (showRam)
                        _line(
                          points,
                          (point) => point.ram,
                          Colors.orangeAccent,
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              children: [
                if (showCpu) _Legend(color: Colors.blueAccent, label: 'CPU'),
                if (showRam) _Legend(color: Colors.orangeAccent, label: 'RAM'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  LineChartBarData _line(
    List<StatsPoint> samples,
    double Function(StatsPoint) value,
    Color color,
  ) {
    return LineChartBarData(
      spots: [
        for (var index = 0; index < samples.length; index++)
          FlSpot(
            index.toDouble(),
            value(samples[index]).clamp(0, 100).toDouble(),
          ),
      ],
      isCurved: true,
      color: color,
      barWidth: 2,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(show: false),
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
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}

class _EmptyStats extends StatelessWidget {
  const _EmptyStats({this.message = 'Conéctate al PC para ver sus métricas.'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Center(child: Text(message, textAlign: TextAlign.center)),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.icon,
    this.percentage,
    this.details,
  });

  final String title;
  final IconData icon;
  final double? percentage;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final progress = percentage;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            if (progress != null) ...[
              Text(
                '${progress.toStringAsFixed(1)}%',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              LinearProgressIndicator(
                value: (progress / 100).clamp(0, 1),
                borderRadius: BorderRadius.circular(8),
              ),
            ] else
              Text(
                details ?? '--',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            if (details != null && progress != null)
              Text(details!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
