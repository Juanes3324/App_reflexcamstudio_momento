import 'package:cloud_firestore/cloud_firestore.dart';

class Business {
  const Business({
    required this.id,
    required this.name,
    required this.contactEmail,
    required this.active,
  });

  final String id;
  final String name;
  final String contactEmail;
  final bool active;
}

class BusinessIdentity {
  const BusinessIdentity({
    required this.businessId,
    required this.requestedName,
    this.role = 'customer',
    this.active = true,
    this.exists = true,
  });

  final String businessId;
  final String requestedName;
  final String role;
  final bool active;
  final bool exists;
}

abstract interface class BusinessRepository {
  Stream<BusinessIdentity> watchIdentity(String uid);
  Stream<Business?> watchBusiness(String businessId);
}

Business businessFromMap(String id, Map<String, dynamic> data) => Business(
  id: id,
  name: data['name'] as String? ?? '',
  contactEmail: data['contactEmail'] as String? ?? '',
  active: data['active'] != false,
);

class FirebaseBusinessRepository implements BusinessRepository {
  FirebaseBusinessRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Stream<BusinessIdentity> watchIdentity(String uid) =>
      _firestore.collection('userProfiles').doc(uid).snapshots().map((profile) {
        final data = profile.data();
        return BusinessIdentity(
          businessId: data?['businessId'] as String? ?? '',
          requestedName: data?['requestedBusinessName'] as String? ?? '',
          role: data?['role'] as String? ?? '',
          active: data?['active'] != false,
          exists: profile.exists,
        );
      });

  @override
  Stream<Business?> watchBusiness(String businessId) => _firestore
      .collection('businesses')
      .doc(businessId)
      .snapshots()
      .map((document) {
        final data = document.data();
        return data == null ? null : businessFromMap(document.id, data);
      });
}
