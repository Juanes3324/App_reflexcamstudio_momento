import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class LocationSearchResult {
  const LocationSearchResult({required this.label, required this.location});

  final String label;
  final LatLng location;
}

abstract interface class LocationSearchRepository {
  Future<List<LocationSearchResult>> search(String query);
}

class PhotonLocationSearchRepository implements LocationSearchRepository {
  PhotonLocationSearchRepository({this.client});

  final http.Client? client;

  @override
  Future<List<LocationSearchResult>> search(String query) async {
    final text = query.trim();
    if (text.length < 3 || text.length > 300) {
      throw ArgumentError('Escribe entre 3 y 300 caracteres para buscar.');
    }
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': text,
      'limit': '6',
    });
    final headers = {
      'User-Agent': 'ReflexcamStudio/1.0 (com.reflexcamstudio.app)',
    };
    final response =
        await (client?.get(uri, headers: headers) ??
                http.get(uri, headers: headers))
            .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError(
        'El servicio de búsqueda no está disponible (${response.statusCode}).',
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map || data['features'] is! List) {
      throw const FormatException('Respuesta de búsqueda no válida.');
    }
    return (data['features'] as List)
        .map((feature) {
          if (feature is! Map ||
              feature['properties'] is! Map ||
              feature['geometry'] is! Map) {
            throw const FormatException(
              'El resultado de búsqueda no es válido.',
            );
          }
          final properties = feature['properties'] as Map;
          final geometry = feature['geometry'] as Map;
          final coordinates = geometry['coordinates'];
          if (geometry['type'] != 'Point' ||
              coordinates is! List ||
              coordinates.length < 2 ||
              coordinates[0] is! num ||
              coordinates[1] is! num) {
            throw const FormatException(
              'El resultado no contiene una ubicación válida.',
            );
          }
          final longitude = (coordinates[0] as num).toDouble();
          final latitude = (coordinates[1] as num).toDouble();
          if (!latitude.isFinite ||
              !longitude.isFinite ||
              latitude.abs() > 90 ||
              longitude.abs() > 180) {
            throw const FormatException(
              'El resultado contiene coordenadas inválidas.',
            );
          }
          String part(String key) {
            final value = properties[key];
            return value is String ? value.trim() : '';
          }

          final street = [
            part('street'),
            part('housenumber'),
          ].where((value) => value.isNotEmpty).join(' ');
          final pieces = [
            part('name'),
            street,
            part('district'),
            part('city'),
            part('state'),
            part('country'),
          ].where((value) => value.isNotEmpty).toSet().toList();
          if (pieces.isEmpty) {
            throw const FormatException(
              'El resultado no tiene nombre ni dirección.',
            );
          }
          return LocationSearchResult(
            label: pieces.join(', '),
            location: LatLng(latitude, longitude),
          );
        })
        .toList(growable: false);
  }
}
