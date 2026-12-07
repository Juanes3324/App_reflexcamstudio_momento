import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:reflexcam_studio/services/admin_repository.dart';
import 'package:reflexcam_studio/services/video_gallery_service.dart';

void main() {
  const project = AdminProject(
    id: 'project',
    bookingId: '',
    clientUid: 'client',
    businessId: 'business',
    title: 'Proyecto',
    status: 'active',
    currentPhaseId: '',
    phases: [],
  );

  test(
    'uploads in bounded chunks and publishes metadata after confirmation',
    () async {
      Map<String, dynamic>? saved;
      final requests = <http.Request>[];
      final progress = <double>[];
      final service = VideoGalleryService(
        baseUri: Uri.parse('https://video.example'),
        auth: _Auth(),
        firestore: _Firestore(),
        saveMetadata: (data) async => saved = data,
        client: MockClient((request) async {
          requests.add(request);
          expect(request.headers['authorization'], 'Bearer firebase-token');
          if (request.method == 'POST') {
            expect(jsonDecode(request.body)['size'], 8388609);
            return http.Response('{"session":"sealed"}', 200);
          }
          if (requests.length == 2) {
            expect(request.headers['content-range'], 'bytes 0-8388607/8388609');
            expect(request.bodyBytes.length, 8388608);
            return http.Response('{"nextOffset":8388608}', 200);
          }
          expect(
            request.headers['content-range'],
            'bytes 8388608-8388608/8388609',
          );
          expect(request.bodyBytes.length, 1);
          return http.Response(
            '{"fileId":"file-id","projectId":"project"}',
            200,
          );
        }),
      );
      addTearDown(service.close);
      await service.upload(
        project,
        XFile.fromData(Uint8List(8388609), path: 'video.mp4'),
        onProgress: progress.add,
      );
      expect(requests.length, 3);
      expect(progress, [8388608 / 8388609, 1]);
      expect(saved?['driveFileId'], 'file-id');
      expect(saved?['projectId'], 'project');
    },
  );

  test('rejects videos larger than 500 MiB without uploading', () async {
    final service = VideoGalleryService(
      baseUri: Uri.parse('https://video.example'),
      auth: _Auth(),
      firestore: _Firestore(),
      client: MockClient((_) async => fail('Unexpected network request')),
    );
    addTearDown(service.close);
    await expectLater(
      service.upload(project, _LargeFile(), onProgress: (_) {}),
      throwsArgumentError,
    );
  });

  test('accepts the exact 500 MiB boundary for upload initiation', () async {
    var started = false;
    final service = VideoGalleryService(
      baseUri: Uri.parse('https://video.example'),
      auth: _Auth(),
      firestore: _Firestore(),
      client: MockClient((request) async {
        started = true;
        expect(jsonDecode(request.body)['size'], maxGalleryVideoBytes);
        return http.Response('{"error":"test stop"}', 500);
      }),
    );
    addTearDown(service.close);
    await expectLater(
      service.upload(project, _LargeFile(atLimit: true), onProgress: (_) {}),
      throwsStateError,
    );
    expect(started, isTrue);
  });

  test('does not publish an unconfirmed upload', () async {
    var published = false;
    final service = VideoGalleryService(
      baseUri: Uri.parse('https://video.example'),
      auth: _Auth(),
      firestore: _Firestore(),
      saveMetadata: (_) async => published = true,
      client: MockClient(
        (request) async => request.method == 'POST'
            ? http.Response('{"session":"sealed"}', 200)
            : http.Response('{"error":"upload failed"}', 500),
      ),
    );
    addTearDown(service.close);
    await expectLater(
      service.upload(
        project,
        XFile.fromData(Uint8List(1), path: 'video.mp4'),
        onProgress: (_) {},
      ),
      throwsStateError,
    );
    expect(published, isFalse);
  });
}

class _Auth extends Fake implements FirebaseAuth {
  @override
  User? get currentUser => _User();
}

class _User extends Fake implements User {
  @override
  String get uid => 'admin';
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      'firebase-token';
}

class _Firestore extends Fake implements FirebaseFirestore {}

class _LargeFile extends Fake implements XFile {
  _LargeFile({this.atLimit = false});

  final bool atLimit;
  @override
  String get name => 'large.mp4';
  @override
  Future<int> length() async => maxGalleryVideoBytes + (atLimit ? 0 : 1);
}
