import 'dart:async';

import 'package:material_ui/material_ui.dart';

class EnergyScreen extends StatefulWidget {
  const EnergyScreen({
    required this.onAction,
    required this.onPowerAction,
    required this.authorizeCriticalAction,
    super.key,
  });

  final Future<void> Function(String action) onAction;
  final Future<bool> Function(String action) onPowerAction;
  final Future<bool> Function() authorizeCriticalAction;

  @override
  State<EnergyScreen> createState() => _EnergyScreenState();
}

class _EnergyScreenState extends State<EnergyScreen> {
  Timer? _countdownTimer;
  String? _scheduledAction;
  int _remainingSeconds = 0;

  Future<void> _confirm(
    BuildContext context,
    String action,
    String label,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label el PC?'),
        content: const Text(
          'El apagado o reinicio se programará en 30 segundos y se puede cancelar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (confirmed != true || !await widget.authorizeCriticalAction()) return;
    if (!await widget.onPowerAction(action) || !mounted) return;

    _countdownTimer?.cancel();
    setState(() {
      _scheduledAction = action;
      _remainingSeconds = 30;
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _scheduledAction = null;
        });
        return;
      }
      setState(() => _remainingSeconds--);
    });
  }

  Future<void> _cancelScheduledAction() async {
    if (!await widget.onPowerAction('cancel') || !mounted) return;
    _countdownTimer?.cancel();
    setState(() {
      _scheduledAction = null;
      _remainingSeconds = 0;
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _runAction(String action) async {
    await widget.onAction(action);
  }

  String get _countdownLabel {
    final verb = _scheduledAction == 'shutdown' ? 'Apagando' : 'Reiniciando';
    return '$verb en $_remainingSeconds s';
  }

  Widget _scheduledActionBanner(BuildContext context) {
    final isShutdown = _scheduledAction == 'shutdown';
    final accent = isShutdown
        ? Theme.of(context).colorScheme.error
        : const Color(0xFFFFB74D);
    return Container(
      key: const ValueKey('scheduled-power-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.65)),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _countdownLabel,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: accent, fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            key: const ValueKey('scheduled-power-cancel'),
            onPressed: _cancelScheduledAction,
            style: TextButton.styleFrom(
              foregroundColor: accent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actions = [
      _EnergyAction(
        label: 'Bloquear pantalla',
        icon: Icons.lock_outline,
        color: theme.colorScheme.primary,
        onPressed: () => _runAction('lock'),
      ),
      _EnergyAction(
        label: 'Suspender',
        icon: Icons.bedtime_outlined,
        color: theme.colorScheme.tertiary,
        onPressed: () => _runAction('sleep'),
      ),
      _EnergyAction(
        label: 'Reiniciar en 30 s',
        icon: Icons.restart_alt,
        color: const Color(0xFFFFB74D),
        onPressed: () => _confirm(context, 'restart', 'Reiniciar'),
      ),
      _EnergyAction(
        label: 'Apagar en 30 s',
        icon: Icons.power_settings_new,
        color: theme.colorScheme.error,
        onPressed: () => _confirm(context, 'shutdown', 'Apagar'),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Energía', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text('Las acciones críticas solicitan confirmación.'),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1100
                ? 4
                : constraints.maxWidth >= 760
                ? 3
                : 2;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: columns == 2 ? 1.2 : 1.1,
              children: [
                for (final action in actions) _EnergyActionCard(action: action),
              ],
            );
          },
        ),
        if (_scheduledAction != null) ...[
          const SizedBox(height: 20),
          _scheduledActionBanner(context),
        ],
      ],
    );
  }
}

class _EnergyAction {
  const _EnergyAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Future<void> Function() onPressed;
}

class _EnergyActionCard extends StatelessWidget {
  const _EnergyActionCard({required this.action});

  final _EnergyAction action;

  @override
  Widget build(BuildContext context) {
    final accent = action.color;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: ValueKey('energy-${action.label}'),
        onTap: action.onPressed,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: 0.24),
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
              ],
            ),
            border: Border.all(color: accent.withValues(alpha: 0.58)),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.09),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(action.icon, size: 32, color: accent),
                const SizedBox(height: 14),
                Text(
                  action.label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
