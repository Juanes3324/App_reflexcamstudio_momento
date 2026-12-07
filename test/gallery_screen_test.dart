import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:reflexcam_studio/screens/gallery_screen.dart';
import 'package:reflexcam_studio/services/gallery_repository.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.reflexcamstudio.app/photo_download');
  final firstPhoto = Uint8List.fromList(
    img.encodeJpg(img.Image(width: 2, height: 2)),
  );
  final secondPhoto = Uint8List.fromList(
    img.encodeJpg(img.Image(width: 3, height: 3)),
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> openPreview(WidgetTester tester, int index) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryScreen(
            repository: _GalleryRepository(firstPhoto, secondPhoto),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('session-Proyecto')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('gallery-photo-$index')));
    await tester.pumpAndSettle();
  }

  testWidgets('opens and downloads the selected photo', (tester) async {
    MethodCall? savedCall;
    messenger.setMockMethodCallHandler(channel, (call) async {
      savedCall = call;
      return true;
    });

    await openPreview(tester, 1);
    expect(find.text('Foto 2 de 2'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Descargar fotografía'));
    await tester.pumpAndSettle();
    expect(savedCall?.method, 'savePhoto');
    expect(savedCall?.arguments['bytes'], orderedEquals(secondPhoto));
    expect(find.text('Fotografía guardada.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery-photo-0')), findsOneWidget);
  });

  testWidgets('reports a cancelled download without claiming success', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    await openPreview(tester, 0);
    await tester.tap(find.byTooltip('Descargar fotografía'));
    await tester.pumpAndSettle();
    expect(find.text('Descarga cancelada.'), findsOneWidget);
    expect(find.text('Fotografía guardada.'), findsNothing);
  });

  testWidgets('reports save errors and allows retrying', (tester) async {
    var attempts = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      attempts++;
      if (attempts == 1) throw PlatformException(code: 'save_failed');
      return true;
    });
    await openPreview(tester, 0);
    await tester.tap(find.byTooltip('Descargar fotografía'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo guardar la fotografía. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Descargar fotografía'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Fotografía guardada.'), findsOneWidget);
  });

  testWidgets('opens and plays a private video with authorization', (
    tester,
  ) async {
    final previous = VideoPlayerPlatform.instance;
    final platform = _VideoPlatform();
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GalleryScreen(
            repository: _VideoRepository(),
            videoPlayback: (id) async => (
              Uri.parse('https://video.example/videos/$id'),
              {'Authorization': 'Bearer test-token'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('session-Proyecto video')));
    await tester.pumpAndSettle();
    expect(find.text('1 video'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gallery-video-video-1')));
    await tester.pump();
    await tester.pump();
    expect(platform.source?.uri, 'https://video.example/videos/video-1');
    expect(platform.source?.httpHeaders['Authorization'], 'Bearer test-token');
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    expect(platform.plays, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(platform.disposals, 1);
  });
}

class _VideoRepository implements GalleryRepository {
  @override
  Future<List<GallerySession>> listMyGalleries() async => const [
    GallerySession(
      bookingId: 'project',
      title: 'Proyecto video',
      category: 'Video',
      scheduledAt: null,
      photos: [],
      videos: [GalleryVideo(id: 'video-1', name: 'Entrega.mp4')],
    ),
  ];
}

class _VideoPlatform extends VideoPlayerPlatform {
  DataSource? source;
  int plays = 0;
  int disposals = 0;
  final _events = StreamController<VideoEvent>();

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    source = options.dataSource;
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    _events.onListen = () => scheduleMicrotask(
      () => _events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 10),
          size: const Size(640, 480),
        ),
      ),
    );
    return _events.stream;
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> play(int playerId) async => plays++;
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> dispose(int playerId) async {
    disposals++;
    await _events.close();
  }

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

class _GalleryRepository implements GalleryRepository {
  _GalleryRepository(this.first, this.second);

  final Uint8List first;
  final Uint8List second;

  @override
  Future<List<GallerySession>> listMyGalleries() async => [
    GallerySession(
      bookingId: 'project',
      title: 'Proyecto',
      category: 'Fotografía',
      scheduledAt: null,
      photos: [
        GalleryPhoto(id: 'first', bytes: first),
        GalleryPhoto(id: 'second', bytes: second),
      ],
    ),
  ];
}
