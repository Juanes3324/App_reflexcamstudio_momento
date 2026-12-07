import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'video_gallery_service.dart';

class GalleryPhoto {
  const GalleryPhoto({required this.id, required this.bytes});

  final String id;
  final Uint8List bytes;
}

class GalleryVideo {
  const GalleryVideo({required this.id, required this.name});

  final String id;
  final String name;
}

class GallerySession {
  const GallerySession({
    required this.bookingId,
    required this.title,
    required this.category,
    required this.scheduledAt,
    required this.photos,
    this.videos = const [],
  });

  final String bookingId;
  final String title;
  final String category;
  final DateTime? scheduledAt;
  final List<GalleryPhoto> photos;
  final List<GalleryVideo> videos;

  String get dateLabel {
    final date = scheduledAt;
    if (date == null) return 'Fecha por confirmar';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String get status =>
      photos.isEmpty && videos.isEmpty ? 'En preparación' : 'Entregada';

  String get mediaCountLabel {
    final parts = <String>[];
    if (photos.isNotEmpty || videos.isEmpty) {
      parts.add(
        '${photos.length} ${photos.length == 1 ? 'fotografía' : 'fotografías'}',
      );
    }
    if (videos.isNotEmpty) {
      parts.add('${videos.length} ${videos.length == 1 ? 'video' : 'videos'}');
    }
    return parts.join(' · ');
  }
}

abstract interface class GalleryRepository {
  Future<List<GallerySession>> listMyGalleries();
}

class FirebaseGalleryRepository implements GalleryRepository {
  FirebaseGalleryRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Future<List<GallerySession>> listMyGalleries() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Inicia sesión para ver tus galerías.');

    final profile = await _firestore.collection('userProfiles').doc(uid).get();
    if (!profile.exists) throw StateError('El perfil no está disponible.');
    final businessId = profile.data()?['businessId'] as String? ?? '';
    if (businessId.isEmpty) return [];
    final projects = await _firestore
        .collection('projects')
        .where('businessId', isEqualTo: businessId)
        .get();
    final grouped =
        <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    var remaining = 120;
    for (final project in projects.docs) {
      if (remaining == 0) break;
      final photos = await _firestore
          .collection('galleryPhotos')
          .where('projectId', isEqualTo: project.id)
          .limit(remaining)
          .get();
      if (photos.docs.isNotEmpty) {
        grouped[project.id] = photos.docs;
      }
      remaining -= photos.docs.length;
    }

    final sessions = <GallerySession>[];
    for (final entry in grouped.entries) {
      final docs = entry.value
        ..sort((a, b) {
          final left = a.data()['createdAt'];
          final right = b.data()['createdAt'];
          if (left is Timestamp && right is Timestamp) {
            return right.compareTo(left);
          }
          return 0;
        });
      final first = docs.first.data();
      final photos = <GalleryPhoto>[
        for (final doc in docs)
          if (doc.data()['image'] is Blob)
            GalleryPhoto(
              id: doc.id,
              bytes: (doc.data()['image'] as Blob).bytes,
            ),
      ];
      final created = first['createdAt'];
      sessions.add(
        GallerySession(
          bookingId: entry.key,
          title: first['projectTitle'] as String? ?? 'Proyecto Reflexcam',
          category: first['category'] as String? ?? 'Fotografía',
          scheduledAt: created is Timestamp ? created.toDate() : null,
          photos: List<GalleryPhoto>.unmodifiable(photos),
        ),
      );
    }
    if (videoServiceUrl.isNotEmpty) {
      var remainingVideos = 120;
      for (final project in projects.docs) {
        if (remainingVideos == 0) break;
        final result = await _firestore
            .collection('galleryVideos')
            .where('projectId', isEqualTo: project.id)
            .limit(remainingVideos)
            .get();
        remainingVideos -= result.docs.length;
        if (result.docs.isEmpty) continue;
        final docs = result.docs
          ..sort((a, b) {
            final left = a.data()['createdAt'];
            final right = b.data()['createdAt'];
            if (left is Timestamp && right is Timestamp) {
              return right.compareTo(left);
            }
            return 0;
          });
        final first = docs.first.data();
        final created = first['createdAt'];
        sessions.add(
          GallerySession(
            bookingId: project.id,
            title: first['projectTitle'] as String? ?? 'Proyecto Reflexcam',
            category: 'Video',
            scheduledAt: created is Timestamp ? created.toDate() : null,
            photos: const [],
            videos: List<GalleryVideo>.unmodifiable(
              docs.map(
                (doc) => GalleryVideo(
                  id: doc.id,
                  name: doc.data()['name'] as String? ?? 'Video',
                ),
              ),
            ),
          ),
        );
      }
    }
    sessions.sort(
      (a, b) => (b.scheduledAt ?? DateTime(0)).compareTo(
        a.scheduledAt ?? DateTime(0),
      ),
    );
    return sessions;
  }
}
