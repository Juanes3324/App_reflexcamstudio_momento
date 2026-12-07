import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

abstract interface class CalendarRepository {
  Future<Set<int>> unavailableDays(DateTime month);
  Future<void> respond(
    String requestId, {
    required String status,
    required int? quoteAmount,
    required String note,
  });
}

class FirebaseCalendarRepository implements CalendarRepository {
  FirebaseCalendarRepository({required this.baseUri, FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance {
    if (baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.hasQuery ||
        baseUri.hasFragment ||
        (baseUri.path.isNotEmpty && baseUri.path != '/')) {
      throw ArgumentError(
        'La URL del calendario debe ser HTTPS y no incluir rutas.',
      );
    }
  }

  final Uri baseUri;
  final FirebaseAuth _auth;

  Future<Map<String, dynamic>> _request(
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Inicia sesión para consultar el calendario.');
    }
    final token = await user.getIdToken();
    if (token == null) throw StateError('No se pudo verificar la sesión.');
    final uri = baseUri.replace(path: path, queryParameters: query);
    final headers = {
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };
    final response =
        await (body == null
                ? http.get(uri, headers: headers)
                : http.post(uri, headers: headers, body: jsonEncode(body)))
            .timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respuesta inválida del calendario.');
    }
    if (response.statusCode != 200) {
      throw StateError(
        decoded['error'] is String
            ? decoded['error'] as String
            : 'No se pudo consultar el calendario.',
      );
    }
    return decoded;
  }

  @override
  Future<Set<int>> unavailableDays(DateTime month) async {
    final key =
        '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';
    final response = await _request('/availability', query: {'month': key});
    final value = response['unavailableDays'];
    if (value is! List) throw const FormatException('Disponibilidad inválida.');
    final result = <int>{};
    for (final item in value) {
      if (item is! String || !RegExp('^$key-\\d{2}\$').hasMatch(item)) {
        throw const FormatException('Fecha no disponible inválida.');
      }
      final day = int.parse(item.substring(8));
      if (day < 1 || day > DateTime(month.year, month.month + 1, 0).day) {
        throw const FormatException('Fecha no disponible inválida.');
      }
      result.add(day);
    }
    return result;
  }

  @override
  Future<void> respond(
    String requestId, {
    required String status,
    required int? quoteAmount,
    required String note,
  }) async {
    final response = await _request(
      '/responses',
      body: {
        'requestId': requestId,
        'status': status,
        'quoteAmount': quoteAmount,
        'note': note,
      },
    );
    if (response['ok'] != true) {
      throw const FormatException('Respuesta de aprobación inválida.');
    }
  }
}
