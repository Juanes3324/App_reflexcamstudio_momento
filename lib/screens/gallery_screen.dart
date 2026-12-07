import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../services/gallery_repository.dart';
import '../services/video_gallery_service.dart';
import '../theme.dart';
import '../widgets/reflex_widgets.dart';

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({
    required this.repository,
    this.videoPlayback,
    super.key,
  });

  final GalleryRepository repository;
  final Future<(Uri, Map<String, String>)> Function(String)? videoPlayback;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  static const _disciplines = ['Todos', 'Fotografía', 'Video'];

  late Future<List<GallerySession>> _sessionsFuture;
  String _selectedDiscipline = 'Todos';
  bool _showPortfolio = false;
  GallerySession? _activeSession;

  @override
  void initState() {
    super.initState();
    _sessionsFuture = widget.repository.listMyGalleries();
  }

  void _reload() {
    setState(() {
      _activeSession = null;
      _sessionsFuture = widget.repository.listMyGalleries();
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeSession = _activeSession;
    if (activeSession != null) return _buildPhotoGallery(activeSession);

    return FutureBuilder<List<GallerySession>>(
      future: _sessionsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _buildError();
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: ReflexColors.orange),
          );
        }

        final allSessions = snapshot.data ?? const <GallerySession>[];
        final matchingSessions = allSessions.where((session) {
          return _selectedDiscipline == 'Todos' ||
              session.category == _selectedDiscipline;
        }).toList();
        final sessions = !_showPortfolio && _selectedDiscipline == 'Todos'
            ? matchingSessions.take(2).toList()
            : matchingSessions;

        return _buildSessions(allSessions, sessions);
      },
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: ReflexColors.orange,
              size: 35,
            ),
            const SizedBox(height: 12),
            const Text(
              'No se pudieron cargar tus galerías.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ReflexColors.text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Revisa tu conexión e inténtalo de nuevo.',
              textAlign: TextAlign.center,
              style: TextStyle(color: ReflexColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Intentar de nuevo'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSessions(
    List<GallerySession> allSessions,
    List<GallerySession> sessions,
  ) {
    return CustomScrollView(
      key: const PageStorageKey('gallery-screen'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Eyebrow(
                    'Entregas privadas',
                    color: ReflexColors.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  '${sessions.length.toString().padLeft(2, '0')} DISPONIBLES',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              itemCount: _disciplines.length,
              separatorBuilder: (context, index) => const SizedBox(width: 7),
              itemBuilder: (context, index) {
                final discipline = _disciplines[index];
                final selected = _selectedDiscipline == discipline;
                return ChoiceChip(
                  key: ValueKey('discipline-$discipline'),
                  label: Text(discipline),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) =>
                      setState(() => _selectedDiscipline = discipline),
                  backgroundColor: ReflexColors.surface,
                  selectedColor: ReflexColors.orange,
                  side: BorderSide(
                    color: selected ? ReflexColors.orange : ReflexColors.line,
                  ),
                  labelStyle: TextStyle(
                    color: selected
                        ? const Color(0xFF17120E)
                        : ReflexColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  shape: const StadiumBorder(),
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tus proyectos',
                    style: TextStyle(
                      color: ReflexColors.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('gallery-refresh'),
                  tooltip: 'Actualizar galerías',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  key: const ValueKey('gallery-portfolio-toggle'),
                  tooltip: _showPortfolio ? 'Mostrar recientes' : 'Ver todas',
                  onPressed: () =>
                      setState(() => _showPortfolio = !_showPortfolio),
                  icon: Icon(
                    _showPortfolio
                        ? Icons.history_rounded
                        : Icons.arrow_forward_rounded,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (sessions.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 24),
              child: Text(
                allSessions.isEmpty
                    ? 'Tus entregas aparecerán aquí cuando Reflexcam las publique.'
                    : 'No hay entregas en esta disciplina.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ReflexColors.muted,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
            sliver: SliverList.separated(
              itemCount: sessions.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _SessionCard(
                session: sessions[index],
                onTap: () => setState(() => _activeSession = sessions[index]),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPhotoGallery(GallerySession session) {
    return CustomScrollView(
      key: const PageStorageKey('gallery-photo-selection'),
      slivers: [
        SliverToBoxAdapter(
          child: ScreenHeader(
            eyebrow: 'Entrega privada · ${session.category}',
            title: session.title,
            subtitle: session.dateLabel,
            trailing: IconButton(
              key: const ValueKey('gallery-back-to-sessions'),
              tooltip: 'Volver a sesiones',
              onPressed: () => setState(() => _activeSession = null),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 15),
            child: SurfaceCard(
              padding: const EdgeInsets.all(14),
              child: const Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    color: ReflexColors.orange,
                    size: 19,
                  ),
                  SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      'Esta galería es visible para las cuentas activas de tu negocio y el equipo autorizado de Reflexcam.',
                      style: TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (session.photos.isEmpty && session.videos.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'La entrega todavía no tiene fotografías publicadas.',
                textAlign: TextAlign.center,
                style: TextStyle(color: ReflexColors.muted, fontSize: 13),
              ),
            ),
          ),
        if (session.photos.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: SliverGrid.builder(
              itemCount: session.photos.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 0.79,
              ),
              itemBuilder: (context, index) => Material(
                color: ReflexColors.surfaceRaised,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  button: true,
                  label:
                      'Ver fotografía ${index + 1} de ${session.photos.length}',
                  child: InkWell(
                    key: ValueKey('gallery-photo-$index'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _PhotoPreview(
                          photo: session.photos[index],
                          position: index + 1,
                          total: session.photos.length,
                        ),
                      ),
                    ),
                    child: Image.memory(
                      session.photos[index].bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (context, error, stackTrace) =>
                          const Center(
                            child: Icon(
                              Icons.image_not_supported_outlined,
                              color: ReflexColors.muted,
                            ),
                          ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (session.videos.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: SliverList.separated(
              itemCount: session.videos.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final video = session.videos[index];
                return ListTile(
                  key: ValueKey('gallery-video-${video.id}'),
                  tileColor: ReflexColors.surfaceRaised,
                  leading: const Icon(Icons.play_circle_outline_rounded),
                  title: Text(video.name),
                  subtitle: const Text('Video privado'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _VideoPreview(
                        video: video,
                        playback: widget.videoPlayback,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
            child: Text(
              session.mediaCountLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ReflexColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VideoPreview extends StatefulWidget {
  const _VideoPreview({required this.video, required this.playback});

  final GalleryVideo video;
  final Future<(Uri, Map<String, String>)> Function(String)? playback;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  VideoPlayerController? _controller;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_controller?.value.hasError == true) _failed = true;
    });
  }

  void _disposePlayer(VideoPlayerController controller) {
    controller.removeListener(_changed);
    unawaited(
      controller.dispose().catchError((Object error) {
        debugPrint('No se pudo liberar el reproductor: $error');
      }),
    );
  }

  Future<void> _load() async {
    final previous = _controller;
    _controller = null;
    if (previous != null) _disposePlayer(previous);
    setState(() {
      _loading = true;
      _failed = false;
    });
    VideoGalleryService? service;
    try {
      final playback = widget.playback;
      final (uri, headers) = playback != null
          ? await playback(widget.video.id)
          : await (service = VideoGalleryService.fromEnvironment()).playback(
              widget.video.id,
            );
      if (!mounted) return;
      final controller = VideoPlayerController.networkUrl(
        uri,
        httpHeaders: headers,
      );
      _controller = controller;
      controller.addListener(_changed);
      await controller.initialize();
      if (mounted) setState(() => _loading = false);
    } catch (error) {
      debugPrint('No se pudo cargar el video privado: $error');
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    } finally {
      service?.close();
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) _disposePlayer(controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.video.name)),
      body: Center(
        child: _loading
            ? const CircularProgressIndicator()
            : _failed || controller == null || !controller.value.isInitialized
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No se pudo reproducir el video.'),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Intentar de nuevo'),
                  ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: controller.value.aspectRatio,
                        child: VideoPlayer(controller),
                      ),
                    ),
                  ),
                  VideoProgressIndicator(controller, allowScrubbing: true),
                  IconButton(
                    tooltip: controller.value.isPlaying
                        ? 'Pausar'
                        : 'Reproducir',
                    onPressed: () async {
                      try {
                        if (controller.value.isPlaying) {
                          await controller.pause();
                        } else {
                          await controller.play();
                        }
                      } catch (error) {
                        debugPrint('No se pudo reproducir el video: $error');
                        if (mounted) setState(() => _failed = true);
                      }
                    },
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PhotoPreview extends StatefulWidget {
  const _PhotoPreview({
    required this.photo,
    required this.position,
    required this.total,
  });

  final GalleryPhoto photo;
  final int position;
  final int total;

  @override
  State<_PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<_PhotoPreview> {
  static const _channel = MethodChannel(
    'com.reflexcamstudio.app/photo_download',
  );
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    String message;
    try {
      final saved = await _channel.invokeMethod<bool>('savePhoto', {
        'bytes': widget.photo.bytes,
      });
      if (saved == null) {
        throw StateError('El sistema no confirmó la descarga.');
      }
      message = saved ? 'Fotografía guardada.' : 'Descarga cancelada.';
    } on PlatformException catch (error) {
      debugPrint('No se pudo guardar la fotografía: $error');
      message = 'No se pudo guardar la fotografía. Inténtalo de nuevo.';
    } on MissingPluginException catch (error) {
      debugPrint('Descarga de fotografías no disponible: $error');
      message = 'La descarga no está disponible en este dispositivo.';
    } on StateError catch (error) {
      debugPrint('No se pudo confirmar la descarga: $error');
      message = 'No se pudo confirmar la descarga.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Foto ${widget.position} de ${widget.total}'),
        actions: [
          IconButton(
            tooltip: 'Descargar fotografía',
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_rounded),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Image.memory(
            widget.photo.bytes,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const Text(
              'No se pudo mostrar la fotografía.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session, required this.onTap});

  final GallerySession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = session.photos.isEmpty ? null : session.photos.first;
    return Material(
      color: ReflexColors.surface,
      child: InkWell(
        key: ValueKey('session-${session.title}'),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: ReflexColors.line, width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 210,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (cover == null)
                      ColoredBox(
                        color: ReflexColors.surfaceRaised,
                        child: Icon(
                          session.videos.isEmpty
                              ? Icons.photo_library_outlined
                              : Icons.video_library_outlined,
                          color: ReflexColors.muted,
                          size: 32,
                        ),
                      )
                    else
                      Image.memory(
                        cover.bytes,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const ColoredBox(
                              color: ReflexColors.surfaceRaised,
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                color: ReflexColors.muted,
                                size: 28,
                              ),
                            ),
                      ),
                    const Positioned(
                      top: 12,
                      left: 12,
                      child: _SessionImageLabel('ENTREGA PRIVADA'),
                    ),
                    Positioned(
                      bottom: 10,
                      right: 10,
                      child: _SessionImageLabel(
                        session.mediaCountLabel.toUpperCase(),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            session.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ReflexColors.text,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          session.dateLabel,
                          style: const TextStyle(
                            color: ReflexColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${session.category} · ${session.photos.length} fotografías disponibles.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          color: ReflexColors.muted,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${session.photos.length} Archivos',
                          style: const TextStyle(
                            color: ReflexColors.muted,
                            fontSize: 11,
                          ),
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.lock_outline_rounded,
                          color: ReflexColors.muted,
                          size: 15,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          session.status,
                          style: const TextStyle(
                            color: ReflexColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionImageLabel extends StatelessWidget {
  const _SessionImageLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xE8202022),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          label,
          style: const TextStyle(
            color: ReflexColors.text,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}
