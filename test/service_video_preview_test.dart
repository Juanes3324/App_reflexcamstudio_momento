import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflexcam_studio/widgets/service_video_preview.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  testWidgets('video starts on tap, pauses and releases its player', (
    tester,
  ) async {
    final previous = VideoPlayerPlatform.instance;
    final platform = _FakeVideoPlatform();
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ServiceVideoPreview(category: 'Video')),
      ),
    );
    expect(platform.creations, 0);
    await tester.tap(find.byTooltip('Reproducir video'));
    await tester.pump();
    await tester.pump();
    expect(platform.plays, 1);
    expect(find.byTooltip('Pausar video'), findsOneWidget);

    final previousPauses = platform.pauses;
    await tester.tap(find.byTooltip('Pausar video'));
    await tester.pump();
    expect(platform.pauses, previousPauses + 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(platform.disposals, 1);
  });

  testWidgets('failed video reports the error and can be retried', (
    tester,
  ) async {
    final previous = VideoPlayerPlatform.instance;
    final platform = _FakeVideoPlatform()..fail = true;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ServiceVideoPreview(category: 'Video')),
      ),
    );
    await tester.tap(find.byTooltip('Reproducir video'));
    await tester.pump();
    await tester.pump();
    expect(find.text('No se pudo reproducir el video.'), findsOneWidget);
    platform.fail = false;
    await tester.tap(find.byTooltip('Reintentar video'));
    await tester.pump();
    await tester.pump();
    expect(platform.plays, 1);
    expect(find.byTooltip('Pausar video'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _FakeVideoPlatform extends VideoPlayerPlatform {
  bool fail = false;
  int creations = 0;
  int plays = 0;
  int pauses = 0;
  int disposals = 0;
  final Map<int, StreamController<VideoEvent>> _events = {};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    expect(options.dataSource.asset, 'assets/images/promotional_video.mp4');
    return ++creations;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final controller = StreamController<VideoEvent>();
    _events[playerId] = controller;
    controller.onListen = () {
      scheduleMicrotask(() {
        if (!controller.hasListener) return;
        if (fail) {
          controller.addError(
            PlatformException(code: 'video_error', message: 'error'),
          );
        } else {
          controller.add(
            VideoEvent(
              eventType: VideoEventType.initialized,
              duration: const Duration(seconds: 24),
              size: const Size(720, 1280),
            ),
          );
        }
      });
    };
    return controller.stream;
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
  Future<void> pause(int playerId) async => pauses++;
  @override
  Future<void> dispose(int playerId) async {
    disposals++;
    await _events.remove(playerId)?.close();
  }

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}
