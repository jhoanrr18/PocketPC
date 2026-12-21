import 'package:material_ui/material_ui.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    required this.stream,
    required this.status,
    super.key,
  });

  final Stream<Map<String, dynamic>>? stream;
  final String status;

  double _number(dynamic value) => value is num ? value.toDouble() : 0;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Estado del PC · $status',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (stream == null)
          const _EmptyStats()
        else
          StreamBuilder<Map<String, dynamic>>(
            stream: stream,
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
              return LayoutBuilder(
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
                    children: [
                      _MetricCard(
                        title: 'CPU',
                        icon: Icons.memory,
                        percentage: _number(stats['cpu']),
                      ),
                      _MetricCard(
                        title: 'RAM',
                        icon: Icons.storage,
                        percentage: _number(ram['porcentaje']),
                        details:
                            '${_number(ram['usada_gb']).toStringAsFixed(2)} / ${_number(ram['total_gb']).toStringAsFixed(2)} GB',
                      ),
                      _MetricCard(
                        title: 'Hilos',
                        icon: Icons.account_tree,
                        details: '${stats['hilos_activos'] ?? '--'} activos',
                      ),
                      _MetricCard(
                        title: 'Disco',
                        icon: Icons.disc_full,
                        percentage: _number(disk['porcentaje']),
                        details:
                            '${_number(disk['usado_gb']).toStringAsFixed(2)} / ${_number(disk['total_gb']).toStringAsFixed(2)} GB',
                      ),
                    ],
                  );
                },
              );
            },
          ),
        const SizedBox(height: 20),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'El historial de gráficas se añadirá en una siguiente etapa.',
            ),
          ),
        ),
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
