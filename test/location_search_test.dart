import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:reflexcam_studio/services/location_search_repository.dart';

void main() {
  test('Photon results include a readable address and correctly ordered coordinates', () async {
    final client = MockClient((request) async {
      expect(request.url.queryParameters['q'], 'Victoria Pereira');
      expect(request.headers['user-agent'], contains('ReflexcamStudio'));
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'features': [
              {
                'properties': {
                  'name': 'Plaza Victoria',
                  'street': 'Carrera 10',
                  'city': 'Pereira',
                  'state': 'Risaralda',
                  'country': 'Colombia',
                },
                'geometry': {
                  'type': 'Point',
                  'coordinates': [-75.69, 4.81],
                },
              },
            ],
          }),
        ),
        200,
      );
    });
    final results = await PhotonLocationSearchRepository(client: client)
        .search('Victoria Pereira');
    expect(
      results.single.label,
      'Plaza Victoria, Carrera 10, Pereira, Risaralda, Colombia',
    );
    expect(results.single.location, const LatLng(4.81, -75.69));
    client.close();
  });

  test('Photon reports invalid responses and service errors', () async {
    final malformed = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'features': [
            {
              'properties': {'name': 'Example'},
              'geometry': {
                'type': 'Point',
                'coordinates': [181, 4],
              },
            },
          ],
        }),
        200,
      ),
    );
    await expectLater(
      PhotonLocationSearchRepository(client: malformed).search('Example'),
      throwsFormatException,
    );
    malformed.close();

    final unavailable = MockClient((_) async => http.Response('', 429));
    await expectLater(
      PhotonLocationSearchRepository(client: unavailable).search('Example'),
      throwsStateError,
    );
    unavailable.close();
  });
}
