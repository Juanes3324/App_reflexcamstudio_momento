import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'booking_repository.dart';
import 'calendar_repository.dart';

class ServiceRequest {
  const ServiceRequest({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.serviceIds,
    required this.serviceTitles,
    required this.extraIds,
    required this.scheduledAt,
    required this.address,
    required this.logistics,
    required this.status,
    required this.quoteAmount,
    required this.adminNote,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String businessId;
  final String userId;
  final List<String> serviceIds;
  final List<String> serviceTitles;
  final List<String> extraIds;
  final DateTime scheduledAt;
  final String address;
  final String logistics;
  final String status;
  final int? quoteAmount;
  final String adminNote;
  final double? latitude;
  final double? longitude;
}

abstract interface class ServiceRequestRepository {
  Future<String> createRequest(String businessId, BookingRequest request);
  Stream<List<ServiceRequest>> watchForBusiness(String businessId);
  Stream<List<ServiceRequest>> watchAll();
  Future<void> updateResponse(
    String requestId, {
    required String status,
    required int? quoteAmount,
    required String note,
  });
}

class FirebaseServiceRequestRepository implements ServiceRequestRepository {
  FirebaseServiceRequestRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    this.calendarRepository,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final CalendarRepository? calendarRepository;
  String? _pendingFingerprint;
  String? _pendingId;

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Inicia sesión para continuar.');
    return uid;
  }

  @override
  Future<String> createRequest(
    String businessId,
    BookingRequest request,
  ) async {
    final uid = _uid();
    final services = request.serviceIds.toList();
    final serviceTitles = request.serviceTitles;
    final extras = request.extraIds.toList()..sort();
    final address = request.address.trim();
    final logistics = request.logistics.trim();
    if (businessId.isEmpty) {
      throw StateError('Espera a que Reflexcam apruebe tu negocio.');
    }
    if (!request.scheduledAt.isAfter(DateTime.now())) {
      throw ArgumentError('Selecciona una fecha y hora futuras.');
    }
    if (services.isEmpty ||
        services.length > 10 ||
        extras.length > 10 ||
        serviceTitles.length != services.length ||
        serviceTitles.any(
          (title) => title.trim().isEmpty || title.length > 180,
        ) ||
        services.toSet().length != services.length ||
        extras.toSet().length != extras.length ||
        [...services, ...extras].any((id) => id.isEmpty || id.length > 128) ||
        address.length > 500 ||
        logistics.length > 2000 ||
        (request.isExternalLocation &&
            address.isEmpty &&
            (request.latitude == null || request.longitude == null)) ||
        ((request.latitude == null) != (request.longitude == null)) ||
        (request.latitude != null &&
            (request.latitude! < -90 || request.latitude! > 90)) ||
        (request.longitude != null &&
            (request.longitude! < -180 || request.longitude! > 180))) {
      throw ArgumentError(
        'Revisa los servicios, la ubicación y las observaciones.',
      );
    }
    final location = {
      'type': request.isExternalLocation ? 'external' : 'studio',
      'address': address,
      if (request.latitude != null) 'latitude': request.latitude,
      if (request.longitude != null) 'longitude': request.longitude,
    };
    final fingerprint = jsonEncode({
      'userId': uid,
      'businessId': businessId,
      'services': services,
      'serviceTitles': serviceTitles,
      'extras': extras,
      'scheduledAt': request.scheduledAt.toUtc().toIso8601String(),
      'location': location,
      'logistics': logistics,
    });
    if (_pendingFingerprint != fingerprint) {
      _pendingFingerprint = fingerprint;
      _pendingId = _firestore.collection('serviceRequests').doc().id;
    }
    final ref = _firestore.collection('serviceRequests').doc(_pendingId!);
    try {
      await _firestore.runTransaction((transaction) async {
        final profile = await transaction.get(
          _firestore.collection('userProfiles').doc(uid),
        );
        final business = await transaction.get(
          _firestore.collection('businesses').doc(businessId),
        );
        if (!profile.exists ||
            profile.data()?['role'] != 'customer' ||
            profile.data()?['active'] == false ||
            profile.data()?['businessId'] != businessId ||
            !business.exists ||
            business.data()?['active'] != true) {
          throw StateError(
            'Tu negocio no está aprobado o tu cuenta está inactiva.',
          );
        }
        transaction.set(ref, {
          'userId': uid,
          'businessId': businessId,
          'serviceIds': services,
          'serviceTitles': serviceTitles,
          'extraIds': extras,
          'scheduledAt': Timestamp.fromDate(request.scheduledAt),
          'location': location,
          'logistics': logistics,
          'fingerprint': fingerprint,
          'status': 'pending',
          'quoteAmount': null,
          'adminNote': '',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'acceptedTermsAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (error, stack) {
      if (error.code != 'permission-denied') rethrow;
      try {
        final existing = await ref.get();
        if (!existing.exists ||
            existing.data()?['userId'] != uid ||
            existing.data()?['businessId'] != businessId ||
            existing.data()?['fingerprint'] != fingerprint) {
          Error.throwWithStackTrace(error, stack);
        }
      } on FirebaseException {
        Error.throwWithStackTrace(error, stack);
      }
    }
    _pendingFingerprint = null;
    _pendingId = null;
    return ref.id;
  }

  ServiceRequest _fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final location = data['location'] as Map;
    return ServiceRequest(
      id: doc.id,
      businessId: data['businessId'] as String,
      userId: data['userId'] as String,
      serviceIds: (data['serviceIds'] as List).cast<String>(),
      serviceTitles: (data['serviceTitles'] as List).cast<String>(),
      extraIds: (data['extraIds'] as List).cast<String>(),
      scheduledAt: (data['scheduledAt'] as Timestamp).toDate(),
      address: location['address'] as String,
      latitude: (location['latitude'] as num?)?.toDouble(),
      longitude: (location['longitude'] as num?)?.toDouble(),
      logistics: data['logistics'] as String,
      status: data['status'] as String,
      quoteAmount: data['quoteAmount'] as int?,
      adminNote: data['adminNote'] as String,
    );
  }

  Stream<List<ServiceRequest>> _watch(
    Query<Map<String, dynamic>> query,
  ) => query.snapshots().map((snapshot) {
    final docs = snapshot.docs.toList()
      ..sort((a, b) {
        final left =
            (a.data()['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        final right =
            (b.data()['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        return right.compareTo(left);
      });
    return docs.map(_fromDocument).toList();
  });

  @override
  Stream<List<ServiceRequest>> watchForBusiness(String businessId) => _watch(
    _firestore
        .collection('serviceRequests')
        .where('businessId', isEqualTo: businessId),
  );

  @override
  Stream<List<ServiceRequest>> watchAll() =>
      _watch(_firestore.collection('serviceRequests'));

  @override
  Future<void> updateResponse(
    String requestId, {
    required String status,
    required int? quoteAmount,
    required String note,
  }) async {
    final uid = _uid();
    final trimmedNote = note.trim();
    if (!{'quoted', 'approved', 'rejected'}.contains(status) ||
        (status != 'rejected' && (quoteAmount == null || quoteAmount <= 0)) ||
        (status == 'rejected' && quoteAmount != null) ||
        (quoteAmount != null &&
            (quoteAmount < 0 || quoteAmount > 1000000000)) ||
        trimmedNote.length > 2000) {
      throw ArgumentError('Revisa el estado, el valor y la observación.');
    }
    final calendar = calendarRepository;
    if (calendar != null) {
      await calendar.respond(
        requestId,
        status: status,
        quoteAmount: quoteAmount,
        note: trimmedNote,
      );
      return;
    }
    final ref = _firestore.collection('serviceRequests').doc(requestId);
    final audit = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('La solicitud no existe.');
      transaction.update(ref, {
        'status': status,
        'quoteAmount': quoteAmount,
        'adminNote': trimmedNote,
        'lastAuditId': audit.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(audit, {
        'actorUid': uid,
        'action': 'respond_service_request',
        'entityType': 'serviceRequest',
        'entityId': requestId,
        'details': {
          'previousStatus': snapshot.data()!['status'],
          'status': status,
          'quoteAmount': quoteAmount,
          'adminNote': trimmedNote,
        },
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
