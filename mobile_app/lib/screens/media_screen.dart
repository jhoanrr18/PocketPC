import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';

const int _bandCount = 20;

/// Estado del reproductor activo en el PC (metadatos + espectro de audio).
class MediaPlayback {
  const MediaPlayback({this.info = const {}, this.bands = const []});

  final Map<String, dynamic> info;
  final List<double> bands;

  bool get available =>
      info['available'] == true && (info['title'] ?? '') != '';
  bool get playing => info['status'] == 'playing';
  String get title => info['title']?.toString() ?? '';
  String get artist => info['artist']?.toString() ?? '';
  String get album => info['album']?.toString() ?? '';
  String get source => info['source']?.toString() ?? 'Reproductor';
  int get positionMs =>
      info['positionMs'] is num ? (info['positionMs'] as num).toInt() : 0;
  int get durationMs =>
      info['durationMs'] is num ? (info['durationMs'] as num).toInt() : 0;
  String? get thumbnail => info['thumbnail']?.toString();

  List<double> get visualBands =>
      bands.isEmpty ? List<double>.filled(_bandCount, 0) : bands;

  double get progress {
    if (durationMs <= 0) return 0;
    return (positionMs / durationMs).clamp(0.0, 1.0);
  }
}

String _formatTime(int milliseconds) {
  final total = math.max(0, milliseconds) ~/ 1000;
  final minutes = total ~/ 60;
  final seconds = total % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

Uint8List? _decodeArt(String? thumbnail) {
  if (thumbnail == null || thumbnail.isEmpty) return null;
  try {
    return base64Decode(thumbnail);
  } on FormatException {
    return null;
  }
}

IconData _sourceIcon(String source) {
  final value = source.toLowerCase();
  if (value.contains('spotify')) return Icons.graphic_eq;
  if (value.contains('youtube')) return Icons.smart_display_outlined;
  if (value.contains('navegador') || value.contains('browser')) {
    return Icons.public;
  }
  return Icons.music_note_outlined;
}

class MediaScreen extends StatelessWidget {
  const MediaScreen({
    required this.stream,
    required this.settings,
    required this.onAction,
    required this.onSettingsChanged,
    super.key,
  });

  final Stream<MediaPlayback> stream;
  final MediaSettings settings;
  final Future<void> Function(String action) onAction;
  final ValueChanged<MediaSettings> onSettingsChanged;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StreamBuilder<MediaPlayback>(
          stream: stream,
          initialData: const MediaPlayback(),
          builder: (context, snapshot) {
            final playback = snapshot.data!;
            if (settings.showNowPlaying) {
              return _NowPlayingCard(playback: playback, onAction: onAction);
            }
            return _CompactControlsCard(playback: playback, onAction: onAction);
          },
        ),
        const SizedBox(height: 16),
        _ReactiveControls(
          settings: settings,
          onSettingsChanged: onSettingsChanged,
        ),
      ],
    );
  }
}

/// Botón de control compacto y elegante.
class _RoundControl extends StatelessWidget {
  const _RoundControl({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
    this.size = 44,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool primary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(icon, size: primary ? 26 : 20);
    final constraints = BoxConstraints.tightFor(width: size, height: size);
    if (primary) {
      return IconButton.filled(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: iconWidget,
        padding: EdgeInsets.zero,
        constraints: constraints,
        style: IconButton.styleFrom(shape: const CircleBorder(), elevation: 2),
      );
    }
    return IconButton.filledTonal(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: iconWidget,
      padding: EdgeInsets.zero,
      constraints: constraints,
      style: IconButton.styleFrom(shape: const CircleBorder()),
    );
  }
}

class _PlaybackControls extends StatelessWidget {
  const _PlaybackControls({required this.playback, required this.onAction});

  final MediaPlayback playback;
  final Future<void> Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final enabled = playback.available;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _RoundControl(
          icon: Icons.skip_previous,
          tooltip: 'Anterior',
          onPressed: enabled ? () => onAction('prev_track') : null,
        ),
        const SizedBox(width: 18),
        _RoundControl(
          icon: playback.playing ? Icons.pause : Icons.play_arrow,
          tooltip: 'Reproducir / Pausar',
          primary: true,
          size: 54,
          onPressed: enabled ? () => onAction('play_pause') : null,
        ),
        const SizedBox(width: 18),
        _RoundControl(
          icon: Icons.skip_next,
          tooltip: 'Siguiente',
          onPressed: enabled ? () => onAction('next_track') : null,
        ),
      ],
    );
  }
}

class _VolumeControls extends StatelessWidget {
  const _VolumeControls({required this.onAction});

  final Future<void> Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.volume_down, size: 18, color: scheme.secondary),
          const SizedBox(width: 6),
          _RoundControl(
            icon: Icons.remove,
            tooltip: 'Bajar volumen',
            size: 38,
            onPressed: () => onAction('volume_down'),
          ),
          _RoundControl(
            icon: Icons.volume_off,
            tooltip: 'Silenciar',
            size: 38,
            onPressed: () => onAction('volume_mute'),
          ),
          _RoundControl(
            icon: Icons.add,
            tooltip: 'Subir volumen',
            size: 38,
            onPressed: () => onAction('volume_up'),
          ),
        ],
      ),
    );
  }
}

class _NowPlayingCard extends StatefulWidget {
  const _NowPlayingCard({required this.playback, required this.onAction});

  final MediaPlayback playback;
  final Future<void> Function(String action) onAction;

  @override
  State<_NowPlayingCard> createState() => _NowPlayingCardState();
}

class _NowPlayingCardState extends State<_NowPlayingCard> {
  String? _thumbnail;
  Uint8List? _art;
  MediaPlayback get playback => widget.playback;
  Future<void> Function(String action) get onAction => widget.onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_thumbnail != playback.thumbnail) {
      _thumbnail = playback.thumbnail;
      _art = _decodeArt(_thumbnail);
    }
    final art = _art;
    return Card(
      key: const ValueKey('now-playing-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: art != null
                        ? Image.memory(art, fit: BoxFit.cover)
                        : Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  scheme.primary.withValues(alpha: 0.28),
                                  scheme.tertiary.withValues(alpha: 0.18),
                                ],
                              ),
                            ),
                            child: Icon(
                              Icons.music_note,
                              size: 34,
                              color: scheme.primary,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        playback.available
                            ? playback.title
                            : 'Sin reproducción',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        playback.available
                            ? (playback.artist.isNotEmpty
                                  ? playback.artist
                                  : playback.album.isNotEmpty
                                  ? playback.album
                                  : 'Artista desconocido')
                            : 'Abre un reproductor en el PC',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (playback.available) ...[
                        const SizedBox(height: 8),
                        _SourceBadge(
                          source: playback.source,
                          playing: playback.playing,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                SizedBox(
                  width: 40,
                  child: Text(
                    _formatTime(playback.positionMs),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: playback.progress,
                      minHeight: 6,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    _formatTime(playback.durationMs),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _PlaybackControls(playback: playback, onAction: onAction),
            const SizedBox(height: 14),
            Center(child: _VolumeControls(onAction: onAction)),
            const SizedBox(height: 18),
            _Equalizer(bands: playback.visualBands),
            const SizedBox(height: 10),
            Text(
              'Espectro de audio real capturado del PC. Compatible con Spotify, '
              'YouTube Music y cualquier reproductor de Windows.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.source, required this.playing});

  final String source;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = playing ? scheme.primary : scheme.secondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: accent.withValues(alpha: 0.14),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_sourceIcon(source), size: 14, color: accent),
          const SizedBox(width: 6),
          Text(
            '$source · ${playing ? 'Reproduciendo' : 'En pausa'}',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: accent, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Pilares de ecualizador reales alimentados por `audio_bands`.
class _Equalizer extends StatelessWidget {
  const _Equalizer({required this.bands});

  final List<double> bands;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 96,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final value in bands)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 90),
                  curve: Curves.easeOut,
                  height: math.max(3, value.clamp(0.0, 1.0) * 92),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [scheme.primary, scheme.tertiary],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Controles compactos cuando la tarjeta "Sonando ahora" está oculta.
class _CompactControlsCard extends StatelessWidget {
  const _CompactControlsCard({required this.playback, required this.onAction});

  final MediaPlayback playback;
  final Future<void> Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('compact-controls-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              playback.available ? playback.title : 'Control multimedia',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            if (playback.available)
              Text(
                playback.artist.isNotEmpty ? playback.artist : playback.source,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
            _PlaybackControls(playback: playback, onAction: onAction),
            const SizedBox(height: 14),
            Center(child: _VolumeControls(onAction: onAction)),
          ],
        ),
      ),
    );
  }
}

class _ReactiveControls extends StatelessWidget {
  const _ReactiveControls({
    required this.settings,
    required this.onSettingsChanged,
  });

  final MediaSettings settings;
  final ValueChanged<MediaSettings> onSettingsChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.graphic_eq,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Efectos en los márgenes',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            SwitchListTile(
              key: const ValueKey('reactive-margins-switch'),
              title: const Text('Reaccionar al ritmo de la música'),
              subtitle: const Text('Bordes que laten con los graves y agudos'),
              value: settings.reactiveMargins,
              onChanged: (value) =>
                  onSettingsChanged(settings.copyWith(reactiveMargins: value)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'waves',
                    icon: Icon(Icons.waves, size: 16),
                    label: Text('Olas'),
                  ),
                  ButtonSegment(
                    value: 'bars',
                    icon: Icon(Icons.equalizer, size: 16),
                    label: Text('Minipilares'),
                  ),
                  ButtonSegment(
                    value: 'pulse',
                    icon: Icon(Icons.blur_on, size: 16),
                    label: Text('Pulsos'),
                  ),
                ],
                selected: {settings.marginStyle},
                onSelectionChanged: (selection) => onSettingsChanged(
                  settings.copyWith(
                    marginStyle: selection.first,
                    reactiveMargins: true,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const ValueKey('show-now-playing-switch'),
              title: const Text('Mostrar «Sonando ahora»'),
              subtitle: const Text('Tarjeta con carátula y progreso'),
              value: settings.showNowPlaying,
              onChanged: (value) =>
                  onSettingsChanged(settings.copyWith(showNowPlaying: value)),
            ),
          ],
        ),
      ),
    );
  }
}
