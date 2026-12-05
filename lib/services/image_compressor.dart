import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

const maxCompressedPhotoBytes = 800000;

/// Reduce una foto a JPEG que cabe en un documento de Firestore (< 1 MiB).
Future<Uint8List> compressPhoto(Uint8List original) =>
    compute(_compress, original);

Uint8List _compress(Uint8List original) {
  final decoded = img.decodeImage(original);
  if (decoded == null) {
    throw const FormatException('El archivo no es una imagen válida.');
  }
  var side = 1600;
  var quality = 78;
  while (true) {
    final resized = decoded.width >= decoded.height
        ? (decoded.width > side ? img.copyResize(decoded, width: side) : decoded)
        : (decoded.height > side
              ? img.copyResize(decoded, height: side)
              : decoded);
    final bytes = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    if (bytes.length <= maxCompressedPhotoBytes) return bytes;
    if (side <= 640) {
      throw const FormatException('No se pudo reducir la foto lo suficiente.');
    }
    side = (side * 0.8).round();
    quality = quality > 60 ? quality - 6 : quality;
  }
}
