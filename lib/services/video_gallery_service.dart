import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'admin_repository.dart';

const videoServiceUrl = String.fromEnvironment('VIDEO_SERVICE_URL');
const maxGalleryVideoBytes = 500 * 1024 * 1024;
const _chunkBytes = 8 * 1024 * 1024;

class VideoGalleryService {
  VideoGalleryService({
    required Uri baseUri,
    required this.auth,
    required this.firestore,
    this.saveMetadata,
    http.Client? client,
  }) : _baseUri = _validateBaseUri(baseUri),
       _client = client ?? http.Client();

  factory VideoGalleryService.fromEnvironment() {
    if (videoServiceUrl.isEmpty) {
      throw StateError('El servicio de videos todavía no está configurado.');
    }
    return VideoGalleryService(
      baseUri: Uri.parse(videoServiceUrl),
      auth: FirebaseAuth.instance,
      firestore: FirebaseFirestore.instance,
    );
  }

  final Uri _baseUri;
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final Future<void> Function(Map<String, dynamic>)? saveMetadata;
  final http.Client _client;

  static Uri _validateBaseUri(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw ArgumentError(
        'La dirección del servicio de videos debe ser HTTPS.',
      );
    }
    return uri;
  }

  Future<String> _token() async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Inicia sesión para acceder a videos.');
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('No se pudo verificar tu sesión.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    required Map<String, String> headers,
    required List<int> body,
  }) async {
    final request = http.Request(method, _baseUri.resolve(path))
      ..followRedirects = false
      ..headers.addAll(headers)
      ..headers['Authorization'] = 'Bearer ${await _token()}'
      ..bodyBytes = body;
    final response = await _client.send(request);
    final content = await response.stream.bytesToString();
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw StateError(
        'El servicio de videos devolvió una respuesta inválida.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded['error'];
      throw StateError(
        message is String ? message : 'No se pudo completar la operación.',
      );
    }
    return decoded;
  }

  Future<void> upload(
    AdminProject project,
    XFile file, {
    required void Function(double) onProgress,
  }) async {
    if (project.businessId.isEmpty) {
      throw StateError('Asigna un negocio al proyecto antes de subir videos.');
    }
    final size = await file.length();
    final name = file.name.trim();
    if (size <= 0 ||
        size > maxGalleryVideoBytes ||
        name.isEmpty ||
        name.length > 180 ||
        !name.toLowerCase().endsWith('.mp4')) {
      throw ArgumentError('Selecciona un archivo MP4 de hasta 500 MiB.');
    }
    final user = auth.currentUser;
    if (user == null) throw StateError('Inicia sesión para subir videos.');
    final started = await _request(
      'POST',
      '/uploads',
      headers: {'Content-Type': 'application/json'},
      body: utf8.encode(
        jsonEncode({
          'projectId': project.id,
          'name': name,
          'size': size,
          'mimeType': 'video/mp4',
        }),
      ),
    );
    final session = started['session'];
    if (session is! String || session.isEmpty) {
      throw StateError('El servicio no confirmó el inicio de la subida.');
    }
    String? fileId;
    for (var start = 0; start < size; start += _chunkBytes) {
      final end = (start + _chunkBytes).clamp(0, size);
      final builder = BytesBuilder(copy: false);
      await for (final part in file.openRead(start, end)) {
        builder.add(part);
      }
      final bytes = builder.takeBytes();
      if (bytes.length != end - start) {
        throw StateError('No se pudo leer el video completo.');
      }
      final result = await _request(
        'PUT',
        '/uploads',
        headers: {
          'Content-Type': 'video/mp4',
          'Content-Range': 'bytes $start-${end - 1}/$size',
          'X-Upload-Session': session,
        },
        body: bytes,
      );
      if (end < size && result['nextOffset'] != end) {
        throw StateError('No se confirmó el fragmento subido.');
      }
      if (end == size) {
        if (result['projectId'] != project.id ||
            result['fileId'] is! String ||
            (result['fileId'] as String).isEmpty) {
          throw StateError('No se confirmó el video subido.');
        }
        fileId = result['fileId'] as String;
      }
      onProgress(end / size);
    }
    try {
      final metadata = <String, dynamic>{
        'projectId': project.id,
        'projectTitle': project.title,
        'driveFileId': fileId,
        'name': name,
        'size': size,
        'authorUid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      };
      final save = saveMetadata;
      if (save == null) {
        await firestore.collection('galleryVideos').add(metadata);
      } else {
        await save(metadata);
      }
    } catch (error) {
      throw StateError(
        'El video llegó a Drive, pero no se confirmó su publicación. '
        'Revisa Drive y la galería antes de reintentar: $error',
      );
    }
  }

  Future<(Uri, Map<String, String>)> playback(String videoId) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(videoId)) {
      throw ArgumentError('El identificador del video no es válido.');
    }
    return (
      _baseUri.resolve('/videos/$videoId'),
      {'Authorization': 'Bearer ${await _token()}'},
    );
  }

  void close() => _client.close();
}
