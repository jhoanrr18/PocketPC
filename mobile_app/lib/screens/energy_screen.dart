import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Estado de energía del PC (uptime y batería) reportado por el agente.
class PowerStatus {
  const PowerStatus({
    this.uptimeSeconds = 0,
    this.hasBattery = false,
    this.batteryPercent,
    this.plugged,
  });

  final int uptimeSeconds;
  final bool hasBattery;
  final int? batteryPercent;
  final bool? plugged;

  factory PowerStatus.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PowerStatus();
    final uptime = json['uptime_seconds'];
    final battery = json['battery_percent'];
    final plugged = json['plugged'];
    return PowerStatus(
      uptimeSeconds: uptime is num ? uptime.toInt() : 0,
      hasBattery: json['has_battery'] == true,
      batteryPercent: battery is num ? battery.toInt() : null,
      plugged: plugged is bool ? plugged : null,
    );
  }

  String get uptimeLabel {
    var seconds = uptimeSeconds;
    if (seconds <= 0) return 'Sin datos';
    final days = seconds ~/ 86400;
    seconds %= 86400;
    final hours = seconds ~/ 3600;
    seconds %= 3600;
    final minutes = seconds ~/ 60;
    if (days > 0) return '$days d $hours h';
    if (hours > 0) return '$hours h $minutes min';
    return '$minutes min';
  }
}

class EnergyScreen extends StatefulWidget {
  const EnergyScreen({
    required this.onAction,
    required this.onPowerAction,
    required this.authorizeCriticalAction,
    this.statsStream,
    this.confirmCritical = true,
    this.onConfirmCriticalChanged,
    super.key,
  });

  final Future<void> Function(String action) onAction;
  final Future<bool> Function(String action, {int? seconds}) onPowerAction;
  final Future<bool> Function() authorizeCriticalAction;
  final Stream<Map<String, dynamic>>? statsStream;
  final bool confirmCritical;
  final ValueChanged<bool>? onConfirmCriticalChanged;

  @override
  State<EnergyScreen> createState() => _EnergyScreenState();
}

class _EnergyScreenState extends State<EnergyScreen> {
  Timer? _countdownTimer;
  String? _scheduledAction;
  int _remainingSeconds = 0;
  late bool _confirmCritical = widget.confirmCritical;

  @override
  void didUpdateWidget(covariant EnergyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.confirmCritical != widget.confirmCritical) {
      _confirmCritical = widget.confirmCritical;
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _runAction(String action) async {
    await widget.onAction(action);
  }

  void _startCountdown(String action, int seconds) {
    _countdownTimer?.cancel();
    setState(() {
      _scheduledAction = action;
      _remainingSeconds = seconds;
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

  Future<void> _confirm(
    BuildContext context,
    String action,
    String label,
  ) async {
    if (_confirmCritical) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$label el PC?'),
          content: const Text(
            'El apagado o reinicio se programará en 30 segundos y se puede '
            'cancelar.',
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
      if (confirmed != true) return;
    }
    if (!await widget.authorizeCriticalAction()) return;
    if (!await widget.onPowerAction(action, seconds: 30) || !mounted) return;
    _startCountdown(action, 30);
  }

  Future<void> _scheduleTimer(int seconds) async {
    if (!await widget.onPowerAction('shutdown', seconds: seconds) ||
        !mounted) {
      return;
    }
    _startCountdown('shutdown', seconds);
  }

  Future<void> _cancelScheduledAction() async {
    if (!await widget.onPowerAction('cancel') || !mounted) return;
    _countdownTimer?.cancel();
    setState(() {
      _scheduledAction = null;
      _remainingSeconds = 0;
    });
  }

  String get _countdownLabel {
    final verb = _scheduledAction == 'shutdown' ? 'Apagando' : 'Reiniciando';
    final time = _remainingSeconds >= 60
        ? '${_remainingSeconds ~/ 60}:'
              '${(_remainingSeconds % 60).toString().padLeft(2, '0')}'
        : '$_remainingSeconds s';
    return '$verb en $time';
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
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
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
    final primaryActions = [
      _EnergyAction(
        label: 'Bloquear pantalla',
        icon: Icons.lock_outline,
        color: theme.colorScheme.primary,
        onPressed: () => _runAction('lock'),
      ),
      _EnergyAction(
        label: 'Suspender',
        icon: Icons.bedtime_outlined,
        color: const Color(0xFF60A5FA),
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
    final extraActions = [
      _EnergyAction(
        label: 'Hibernar',
        icon: Icons.nightlight_round,
        color: const Color(0xFF818CF8),
        onPressed: () => _runAction('hibernate'),
      ),
      _EnergyAction(
        label: 'Cerrar sesión',
        icon: Icons.logout,
        color: const Color(0xFFA78BFA),
        onPressed: () => _runAction('logout'),
      ),
      _EnergyAction(
        label: 'Apagar pantalla',
        icon: Icons.monitor_outlined,
        color: const Color(0xFF34D399),
        onPressed: () => _runAction('screen_off'),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Energía', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Controla el PC de forma segura. Las acciones críticas solicitan '
          'confirmación.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        _PowerStatusCard(stream: widget.statsStream),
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
                for (final action in primaryActions)
                  _EnergyActionCard(action: action),
              ],
            );
          },
        ),
        if (_scheduledAction != null) ...[
          const SizedBox(height: 20),
          _scheduledActionBanner(context),
        ],
        const SizedBox(height: 20),
        _ExtraActionsCard(actions: extraActions),
        const SizedBox(height: 16),
        _ShutdownTimerCard(
          active: _scheduledAction == 'shutdown' && _remainingSeconds > 60,
          onSchedule: _scheduleTimer,
          onCancel: _scheduledAction == null ? null : _cancelScheduledAction,
        ),
        const SizedBox(height: 16),
        _SafetyCard(
          confirmCritical: _confirmCritical,
          onChanged: (value) {
            setState(() => _confirmCritical = value);
            widget.onConfirmCriticalChanged?.call(value);
          },
        ),
      ],
    );
  }
}

class _PowerStatusCard extends StatelessWidget {
  const _PowerStatusCard({required this.stream});

  final Stream<Map<String, dynamic>>? stream;

  @override
  Widget build(BuildContext context) {
    final stream = this.stream;
    if (stream == null) {
      return const _PowerStatusTile(status: PowerStatus());
    }
    return StreamBuilder<Map<String, dynamic>>(
      stream: stream,
      initialData: const {},
      builder: (context, snapshot) {
        final power = snapshot.data?['power'];
        return _PowerStatusTile(
          status: PowerStatus.fromJson(
            power is Map ? Map<String, dynamic>.from(power) : null,
          ),
        );
      },
    );
  }
}

class _PowerStatusTile extends StatelessWidget {
  const _PowerStatusTile({required this.status});

  final PowerStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primary.withValues(alpha: 0.16),
                border: Border.all(color: scheme.primary.withValues(alpha: 0.5)),
              ),
              child: Icon(Icons.memory, color: scheme.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Estado de energía',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 15,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Encendido: ${status.uptimeLabel}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (status.hasBattery && status.batteryPercent != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          status.plugged == true
                              ? Icons.power
                              : Icons.battery_std,
                          size: 15,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Batería: ${status.batteryPercent}%'
                          '${status.plugged == true ? ' · Cargando' : ''}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    const SizedBox(height: 2),
                    Text(
                      'Equipo de escritorio',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtraActionsCard extends StatelessWidget {
  const _ExtraActionsCard({required this.actions});

  final List<_EnergyAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.more_horiz,
                  size: 20,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                Text('Más opciones', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final action in actions)
                  OutlinedButton.icon(
                    key: ValueKey('energy-${action.label}'),
                    onPressed: action.onPressed,
                    icon: Icon(action.icon, size: 18, color: action.color),
                    label: Text(action.label),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: action.color,
                      side: BorderSide(color: action.color.withValues(alpha: 0.6)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShutdownTimerCard extends StatelessWidget {
  const _ShutdownTimerCard({
    required this.active,
    required this.onSchedule,
    required this.onCancel,
  });

  final bool active;
  final Future<void> Function(int seconds) onSchedule;
  final Future<void> Function()? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const options = [
      (label: '15 min', seconds: 900),
      (label: '30 min', seconds: 1800),
      (label: '1 h', seconds: 3600),
    ];
    return Card(
      key: const ValueKey('shutdown-timer-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 20, color: theme.colorScheme.secondary),
                const SizedBox(width: 8),
                Text(
                  'Temporizador de apagado',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Programa el apagado del PC con cuenta regresiva.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final option in options)
                  FilledButton.tonal(
                    key: ValueKey('shutdown-timer-${option.label}'),
                    onPressed: () => onSchedule(option.seconds),
                    child: Text(option.label),
                  ),
                if (active && onCancel != null)
                  OutlinedButton.icon(
                    key: const ValueKey('shutdown-timer-cancel'),
                    onPressed: onCancel,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Cancelar'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyCard extends StatelessWidget {
  const _SafetyCard({required this.confirmCritical, required this.onChanged});

  final bool confirmCritical;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text('Seguridad', style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          SwitchListTile(
            key: const ValueKey('energy-confirm-switch'),
            title: const Text('Confirmar antes de apagar o reiniciar'),
            subtitle: const Text('Evita apagados o reinicios por toques accidentales'),
            value: confirmCritical,
            onChanged: onChanged,
          ),
        ],
      ),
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
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
