import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme.dart';
import 'reflex_widgets.dart';

class ServiceVideoPreview extends StatefulWidget {
  const ServiceVideoPreview({required this.category, super.key});

  final String category;

  @override
  State<ServiceVideoPreview> createState() => _ServiceVideoPreviewState();
}

class _ServiceVideoPreviewState extends State<ServiceVideoPreview> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;

  void _disposeController(VideoPlayerController controller) {
    controller.removeListener(_onChanged);
    unawaited(
      controller.dispose().catchError((Object error) {
        debugPrint('No se pudo liberar el reproductor: $error');
      }),
    );
  }

  void _onChanged() {
    if (!mounted) return;
    final controller = _controller;
    if (controller != null && controller.value.hasError) {
      debugPrint(
        'Error al reproducir el video: ${controller.value.errorDescription}',
      );
      setState(() => _failed = true);
    } else {
      setState(() {});
    }
  }

  Future<void> _toggle() async {
    if (_loading) return;
    var controller = _controller;
    if (_failed && controller != null) {
      _controller = null;
      _disposeController(controller);
      controller = null;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      if (controller == null) {
        controller = VideoPlayerController.asset(
          'assets/images/promotional_video.mp4',
        );
        _controller = controller;
        controller.addListener(_onChanged);
        await controller.initialize();
      }
      if (!mounted) return;
      if (controller.value.isPlaying) {
        await controller.pause();
      } else {
        await controller.play();
      }
    } catch (error) {
      debugPrint('No se pudo reproducir el video: $error');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      _disposeController(controller);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready =
        controller != null && controller.value.isInitialized && !_failed;
    final playing = ready && controller.value.isPlaying;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 164,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (ready)
              ColoredBox(
                color: Colors.black,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: controller.value.aspectRatio,
                    child: VideoPlayer(controller),
                  ),
                ),
              )
            else
              Image.asset(
                'assets/images/promotional_video.jpg',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const ColoredBox(
                  color: ReflexColors.surfaceRaised,
                  child: Center(child: Text('Imagen no disponible')),
                ),
              ),
            Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: TagPill(widget.category),
              ),
            ),
            Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : IconButton.filled(
                      tooltip: _failed
                          ? 'Reintentar video'
                          : playing
                          ? 'Pausar video'
                          : 'Reproducir video',
                      onPressed: _toggle,
                      icon: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
            ),
            if (_failed)
              const Align(
                alignment: Alignment.bottomCenter,
                child: ColoredBox(
                  color: Colors.black87,
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Text('No se pudo reproducir el video.'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
