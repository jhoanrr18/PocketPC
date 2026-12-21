import 'package:material_ui/material_ui.dart';

class MediaScreen extends StatelessWidget {
  const MediaScreen({required this.onAction, super.key});

  final Future<void> Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final controls = [
      ('prev_track', 'Anterior', Icons.skip_previous),
      ('play_pause', 'Play / Pause', Icons.play_arrow),
      ('next_track', 'Siguiente', Icons.skip_next),
      ('volume_down', 'Volumen -', Icons.volume_down),
      ('volume_mute', 'Silenciar', Icons.volume_off),
      ('volume_up', 'Volumen +', Icons.volume_up),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Control multimedia',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 600 ? 3 : 2;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: controls.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.35,
              ),
              itemBuilder: (context, index) {
                final (action, label, icon) = controls[index];
                return FilledButton.tonalIcon(
                  onPressed: () => onAction(action),
                  icon: Icon(icon),
                  label: Text(label),
                );
              },
            );
          },
        ),
      ],
    );
  }
}
