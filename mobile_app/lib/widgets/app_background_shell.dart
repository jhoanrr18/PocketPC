import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/services/media_object_url.dart';
import '../models/app_settings.dart';

class AppBackgroundShell extends StatefulWidget {
  const AppBackgroundShell({
    required this.settings,
    required this.child,
    this.mediaUri,
    this.token,
    this.loadMediaBytes,
    this.onBackgroundError,
    this.overlay,
    super.key,
  });

  final AppSettings settings;
  final Widget child;
  final Uri? mediaUri;
  final String? token;
  final Future<Uint8List> Function(String filename)? loadMediaBytes;
  final ValueChanged<Object>? onBackgroundError;
  final Widget? overlay;

  @override
  State<AppBackgroundShell> createState() => _AppBackgroundShellState();
}

class _AppBackgroundShellState extends State<AppBackgroundShell>
    with WidgetsBindingObserver {
  bool _visible = true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    unawaited(_setVideoPlayback());
  }

  VideoPlayerController? _videoController;
  String? _videoObjectUrl;
  String? _reportedImageUri;
  int _videoGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_configureVideo());
  }

  @override
  void didUpdateWidget(covariant AppBackgroundShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaUri != widget.mediaUri ||
        oldWidget.token != widget.token ||
        oldWidget.settings.background.type != widget.settings.background.type ||
        oldWidget.settings.background.filename !=
            widget.settings.background.filename ||
        oldWidget.settings.theme.oledMode != widget.settings.theme.oledMode) {
      unawaited(_configureVideo());
    } else if (oldWidget.settings.accessibility.reduceMotion !=
            widget.settings.accessibility.reduceMotion &&
        _videoController?.value.isInitialized == true) {
      unawaited(_setVideoPlayback());
    }
  }

  Future<void> _configureVideo() async {
    final generation = ++_videoGeneration;
    final previousController = _videoController;
    final previousObjectUrl = _videoObjectUrl;
    _videoController = null;
    _videoObjectUrl = null;
    if (previousController != null) await previousController.dispose();
    if (previousObjectUrl != null) revokeMediaObjectUrl(previousObjectUrl);
    if (!mounted ||
        widget.settings.theme.oledMode ||
        widget.settings.background.type != 'video' ||
        widget.mediaUri == null ||
        widget.token == null) {
      return;
    }

    try {
      var source = widget.mediaUri!;
      var headers = {'X-Token': widget.token!};
      if (kIsWeb) {
        final loadMediaBytes = widget.loadMediaBytes;
        if (loadMediaBytes == null) {
          throw StateError('No se configuró la descarga segura del video.');
        }
        final filename = widget.settings.background.filename;
        if (filename == null) {
          throw const FormatException('El fondo de video no tiene archivo.');
        }
        final bytes = await loadMediaBytes(filename);
        if (!mounted || generation != _videoGeneration) return;
        final objectUrl = await createMediaObjectUrl(
          bytes,
          filename.toLowerCase().endsWith('.webm') ? 'video/webm' : 'video/mp4',
        );
        if (!mounted || generation != _videoGeneration) {
          revokeMediaObjectUrl(objectUrl);
          return;
        }
        _videoObjectUrl = objectUrl;
        source = Uri.parse(objectUrl);
        headers = {};
      }

      final controller = VideoPlayerController.networkUrl(
        source,
        httpHeaders: headers,
      );
      _videoController = controller;
      await controller.initialize();
      if (!mounted || generation != _videoGeneration) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      if (_visible && !widget.settings.accessibility.reduceMotion) {
        await controller.play();
      }
      if (mounted && generation == _videoGeneration) setState(() {});
    } on Exception catch (error) {
      if (mounted && generation == _videoGeneration) {
        final controller = _videoController;
        _videoController = null;
        if (controller != null) await controller.dispose();
        final objectUrl = _videoObjectUrl;
        _videoObjectUrl = null;
        if (objectUrl != null) revokeMediaObjectUrl(objectUrl);
        widget.onBackgroundError?.call(error);
        setState(() {});
      }
    }
  }

  Future<void> _setVideoPlayback() async {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;
    if (!_visible || widget.settings.accessibility.reduceMotion) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  Widget _backgroundImage() {
    final background = widget.settings.background;
    final uri = widget.mediaUri;
    final filename = background.filename;
    if (uri == null || filename == null || widget.token == null) {
      return const SizedBox.expand();
    }
    if (background.type == 'gif' &&
        widget.settings.accessibility.reduceMotion) {
      final loadMediaBytes = widget.loadMediaBytes;
      if (loadMediaBytes == null) return const SizedBox.expand();
      return _StaticGifBackground(
        key: ValueKey('${uri.toString()}:${widget.token}'),
        filename: filename,
        loadMediaBytes: loadMediaBytes,
        onError: widget.onBackgroundError,
      );
    }
    return Image.network(
      uri.toString(),
      cacheWidth:
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .ceil()
              .clamp(1, 1920),
      headers: {'X-Token': widget.token!},
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        if (_reportedImageUri != uri.toString()) {
          _reportedImageUri = uri.toString();
          widget.onBackgroundError?.call(error);
        }
        return const SizedBox.expand();
      },
    );
  }

  Widget _backgroundVideo() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.expand();
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: controller.value.size.width,
        height: controller.value.size.height,
        child: VideoPlayer(controller),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ++_videoGeneration;
    final controller = _videoController;
    if (controller != null) unawaited(controller.dispose());
    final objectUrl = _videoObjectUrl;
    if (objectUrl != null) revokeMediaObjectUrl(objectUrl);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;
    final showMultimedia =
        !settings.theme.oledMode &&
        settings.background.filename != null &&
        settings.background.type != 'none';
    final background = !showMultimedia
        ? const SizedBox.expand()
        : switch (settings.background.type) {
            'image' || 'gif' => _backgroundImage(),
            'video' => _backgroundVideo(),
            _ => const SizedBox.expand(),
          };
    final mediaQuery = MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(settings.accessibility.textScale));

    return ColoredBox(
      color: backgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: RepaintBoundary(child: background)),
          if (showMultimedia &&
              settings.background.blur > 0 &&
              settings.background.type != 'none')
            Positioned.fill(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: settings.background.blur,
                    sigmaY: settings.background.blur,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          if (showMultimedia)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(
                  alpha: settings.background.opacity,
                ),
              ),
            ),
          MediaQuery(data: mediaQuery, child: widget.child),
          if (widget.overlay != null) Positioned.fill(child: widget.overlay!),
        ],
      ),
    );
  }
}

class _StaticGifBackground extends StatefulWidget {
  const _StaticGifBackground({
    required this.filename,
    required this.loadMediaBytes,
    this.onError,
    super.key,
  });

  final String filename;
  final Future<Uint8List> Function(String filename) loadMediaBytes;
  final ValueChanged<Object>? onError;

  @override
  State<_StaticGifBackground> createState() => _StaticGifBackgroundState();
}

class _StaticGifBackgroundState extends State<_StaticGifBackground> {
  ui.Image? _image;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFirstFrame());
  }

  @override
  void didUpdateWidget(covariant _StaticGifBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filename != widget.filename) {
      _image?.dispose();
      _image = null;
      unawaited(_loadFirstFrame());
    }
  }

  Future<void> _loadFirstFrame() async {
    final generation = ++_loadGeneration;
    try {
      final bytes = await widget.loadMediaBytes(widget.filename);
      final codec = await ui.instantiateImageCodec(bytes);
      final firstFrame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted || generation != _loadGeneration) {
        firstFrame.image.dispose();
        return;
      }
      setState(() => _image = firstFrame.image);
    } on Exception catch (error) {
      if (mounted) widget.onError?.call(error);
    }
  }

  @override
  void dispose() {
    ++_loadGeneration;
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawImage(image: _image, fit: BoxFit.cover);
  }
}
