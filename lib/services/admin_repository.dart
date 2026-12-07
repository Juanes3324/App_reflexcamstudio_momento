import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'business_repository.dart';
import 'project_timeline.dart';

const productBrandingDefaultImageUrl =
    'https://images.unsplash.com/photo-1523275335684-37898b6baf28?auto=format&fit=crop&w=1000&q=85';
const promotionalVideoDefaultImageUrl =
    'https://images.unsplash.com/photo-1492691527719-9d1e07e534b4?auto=format&fit=crop&w=1000&q=85';
const eventCoverageDefaultImageUrl =
    'https://images.unsplash.com/photo-1503095396549-807759245b35?auto=format&fit=crop&w=1000&q=85';
const fashionLookbookDefaultImageUrl =
    'https://images.unsplash.com/photo-1529139574466-a303027c1d8b?auto=format&fit=crop&w=1000&q=85';

class AdminContext {
  const AdminContext({
    required this.isAdmin,
    required this.role,
    required this.permissions,
    required this.currentUserId,
  });

  final bool isAdmin;
  final String? role;
  final List<String> permissions;
  final String currentUserId;
}

class AdminService {
  const AdminService({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.price,
    required this.imageUrl,
    required this.deliverable,
    required this.active,
  });

  final String id;
  final String title;
  final String category;
  final String description;
  final int price;
  final String imageUrl;
  final String deliverable;
  final bool active;

  bool get hasPromotionalVideo =>
      id == 'promotional_video' && imageUrl == promotionalVideoDefaultImageUrl;

  String? get coverAsset => switch ((id, imageUrl)) {
    ('product_branding', productBrandingDefaultImageUrl) =>
      'assets/images/product_branding.jpg',
    ('event_coverage', eventCoverageDefaultImageUrl) =>
      'assets/images/event_coverage.jpg',
    ('fashion_lookbook', fashionLookbookDefaultImageUrl) =>
      'assets/images/fashion_lookbook.jpg',
    _ => null,
  };

  factory AdminService.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? const <String, dynamic>{};
    return AdminService(
      id: document.id,
      title: data['title'] as String? ?? '',
      category: data['category'] as String? ?? '',
      description: data['description'] as String? ?? '',
      price: (data['price'] as num?)?.toInt() ?? 0,
      imageUrl: data['imageUrl'] as String? ?? '',
      deliverable: data['deliverable'] as String? ?? '',
      active: data['active'] as bool? ?? true,
    );
  }
}

class AdminUser {
  const AdminUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.active,
    required this.role,
    required this.permissions,
    required this.isCurrentUser,
    this.businessId = '',
    this.requestedBusinessName = '',
  });

  final String uid;
  final String email;
  final String displayName;
  final bool active;
  final String role;
  final List<String> permissions;
  final bool isCurrentUser;
  final String businessId;
  final String requestedBusinessName;
}

class ProjectPhase {
  const ProjectPhase({
    required this.id,
    required this.title,
    required this.description,
    required this.order,
    required this.status,
  });

  final String id;
  final String title;
  final String description;
  final int order;
  final String status;
}

class AdminProject {
  const AdminProject({
    required this.id,
    required this.bookingId,
    required this.clientUid,
    required this.title,
    required this.status,
    required this.currentPhaseId,
    required this.phases,
    this.progressBasisPoints,
    this.businessId = '',
  });

  final String id;
  final String bookingId;
  final String clientUid;
  final String title;
  final String status;
  final String currentPhaseId;
  final List<ProjectPhase> phases;
  final int? progressBasisPoints;
  final String businessId;
}

class ProjectHistoryEntry {
  const ProjectHistoryEntry({
    required this.id,
    required this.phaseId,
    required this.phaseTitle,
    required this.previousStatus,
    required this.status,
    required this.observation,
    required this.actorUid,
  });

  final String id;
  final String phaseId;
  final String phaseTitle;
  final String previousStatus;
  final String status;
  final String observation;
  final String actorUid;
}

abstract interface class AdminRepository {
  String get currentUserId;
  Future<AdminContext> getContext();
  Future<void> seedExistingCatalog();
  Future<List<AdminService>> listServices();
  Future<void> createOrUpdateService(AdminService service, bool isUpdate);
  Future<void> setServiceActive(String id, bool active);
  Future<void> deleteService(String id);
  Future<List<AdminUser>> listUsers();
  Future<List<AdminUser>> listProjectClients();
  Future<void> setUserRole(String uid, String role);
  Future<void> setUserActive(String uid, bool active);
  Future<List<AdminProject>> listProjects();
  Future<void> createProject({
    required String clientUid,
    required String title,
  });
  Future<void> assignProjectBusiness(String projectId, String businessId);
  Future<(AdminProject, List<ProjectHistoryEntry>)> getProjectHistory(
    String projectId,
  );
  Future<void> configureProjectPhases(
    String projectId,
    List<ProjectPhase> phases,
  );
  Future<void> updateProjectPhase(
    String projectId,
    String phaseId,
    String status,
    String observation,
  );
  Future<void> selectProjectPhase(
    String projectId,
    String phaseId,
    String observation, {
    required bool migrateLegacy,
  });
  Stream<List<AdminService>> watchActiveServices();
  Future<void> uploadGalleryPhoto(AdminProject project, Uint8List image);
  Future<List<Business>> listBusinesses();
  Future<void> saveBusiness({
    String? id,
    required String name,
    required String contactEmail,
    required bool active,
  });
  Future<void> setUserBusiness(String uid, String businessId);
}

class FirebaseAdminRepository implements AdminRepository {
  FirebaseAdminRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  static const _rolePermissions = <String, List<String>>{
    'super_admin': [
      'services.manage',
      'users.manage',
      'projects.manage',
      'audit.view',
    ],
    'admin': [
      'services.manage',
      'users.manage',
      'projects.manage',
      'audit.view',
    ],
    'service_manager': ['services.manage'],
    'user_manager': ['users.manage'],
    'project_manager': ['projects.manage'],
    'customer': [],
  };

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  String get currentUserId => _auth.currentUser?.uid ?? '';

  String _requireUserId() {
    final uid = currentUserId;
    if (uid.isEmpty) throw StateError('Inicia sesión para continuar.');
    return uid;
  }

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _firestore.collection('userProfiles').doc(uid);

  Map<String, dynamic> _auditData({
    required String actorUid,
    required String action,
    required String entityType,
    required String entityId,
    Map<String, Object?> details = const {},
  }) => {
    'actorUid': actorUid,
    'action': action,
    'entityType': entityType,
    'entityId': entityId,
    'details': details,
    'createdAt': FieldValue.serverTimestamp(),
  };

  @override
  Future<AdminContext> getContext() async {
    final uid = currentUserId;
    if (uid.isEmpty) {
      return const AdminContext(
        isAdmin: false,
        role: null,
        permissions: [],
        currentUserId: '',
      );
    }

    final snapshot = await _profile(uid).get();
    final data = snapshot.data() ?? const <String, dynamic>{};
    final role = data['role'] as String?;
    final permissions = _rolePermissions[role] ?? const <String>[];
    final active = data['active'] != false;
    return AdminContext(
      isAdmin: active && permissions.isNotEmpty,
      role: role,
      permissions: permissions,
      currentUserId: uid,
    );
  }

  @override
  Future<void> seedExistingCatalog() async {
    final actorUid = _requireUserId();
    final services = <(String, Map<String, Object?>)>[
      (
        'product_branding',
        {
          'title': 'Fotografía de Producto & Branding',
          'category': 'Fotografía',
          'description': 'Tomas en alta resolución para ecommerce, catálogo y redes con iluminación profesional y retoque.',
          'price': 350000,
          'imageUrl': productBrandingDefaultImageUrl,
          'deliverable': '30 fotos retocadas',
          'active': true,
        },
      ),
      (
        'promotional_video',
        {
          'title': 'Video Promocional & Reels',
          'category': 'Video',
          'description': 'Producción audiovisual y reels verticales listos para tus plataformas.',
          'price': 200000,
          'imageUrl': promotionalVideoDefaultImageUrl,
          'deliverable': '3 formatos editados',
          'active': true,
        },
      ),
      (
        'event_coverage',
        {
          'title': 'Cobertura de Evento',
          'category': 'Fotografía',
          'description': 'Registro documental de congresos, pasarelas y lanzamientos de producto.',
          'price': 250000,
          'imageUrl': eventCoverageDefaultImageUrl,
          'deliverable': 'Galería digital rápida',
          'active': true,
        },
      ),
      (
        'fashion_lookbook',
        {
          'title': 'Lookbook & Moda Editorial',
          'category': 'Fotografía',
          'description': 'Dirección de arte, modelos y estilismo en locaciones para tu colección.',
          'price': 250000,
          'imageUrl': fashionLookbookDefaultImageUrl,
          'deliverable': 'Full production pack',
          'active': true,
        },
      ),
    ];
    final extras = <(String, Map<String, Object?>)>[
      (
        'styling_assistant',
        {'title': 'Asistente de estilismo', 'price': 80000, 'active': true},
      ),
      (
        'extra_lighting',
        {'title': 'Iluminación extra', 'price': 50000, 'active': true},
      ),
      (
        'express_delivery',
        {'title': 'Entrega express', 'price': 70000, 'active': true},
      ),
    ];
    final entries = [
      ...services.map(
        (entry) => (_firestore.collection('services').doc(entry.$1), entry.$2),
      ),
      ...extras.map(
        (entry) => (_firestore.collection('extras').doc(entry.$1), entry.$2),
      ),
    ];
    final auditRef = _firestore.collection('auditLogs').doc();

    await _firestore.runTransaction((transaction) async {
      final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final entry in entries) {
        snapshots.add(await transaction.get(entry.$1));
      }
      for (var index = 0; index < entries.length; index++) {
        if (snapshots[index].exists) continue;
        transaction.set(entries[index].$1, {
          ...entries[index].$2,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'seed_existing_catalog',
          entityType: 'catalog',
          entityId: 'services',
          details: {'count': services.length},
        ),
      );
    });
  }

  @override
  Future<List<AdminService>> listServices() async {
    final snapshot = await _firestore
        .collection('services')
        .orderBy('title')
        .get();
    return snapshot.docs
        .where((document) => document.data()['archived'] != true)
        .map(AdminService.fromDocument)
        .toList();
  }

  @override
  Future<void> createOrUpdateService(
    AdminService service,
    bool isUpdate,
  ) async {
    final actorUid = _requireUserId();
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(service.id) ||
        service.title.trim().isEmpty ||
        service.category.trim().isEmpty ||
        service.description.trim().isEmpty ||
        service.price < 0) {
      throw ArgumentError('Revisa los datos del servicio.');
    }

    final ref = _firestore.collection('services').doc(service.id);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (isUpdate && !snapshot.exists) {
        throw StateError('El servicio no existe.');
      }
      if (!isUpdate && snapshot.exists) {
        throw StateError('Ya existe un servicio con ese identificador.');
      }
      transaction.set(ref, {
        'title': service.title.trim(),
        'category': service.category.trim(),
        'description': service.description.trim(),
        'price': service.price,
        'imageUrl': service.imageUrl.trim(),
        'deliverable': service.deliverable.trim(),
        'active': service.active,
        'archived': false,
        if (isUpdate)
          'createdAt':
              snapshot.data()?['createdAt'] ?? FieldValue.serverTimestamp()
        else
          'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: isUpdate ? 'update_service' : 'create_service',
          entityType: 'service',
          entityId: service.id,
          details: {
            'title': service.title.trim(),
            'category': service.category.trim(),
            'price': service.price,
            'active': service.active,
          },
        ),
      );
    });
  }

  @override
  Future<void> setServiceActive(String id, bool active) async {
    final actorUid = _requireUserId();
    final ref = _firestore.collection('services').doc(id);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El servicio no existe.');
      transaction.update(ref, {
        'active': active,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'set_service_active',
          entityType: 'service',
          entityId: id,
          details: {'active': active},
        ),
      );
    });
  }

  @override
  Future<void> deleteService(String id) async {
    final actorUid = _requireUserId();
    final ref = _firestore.collection('services').doc(id);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El servicio no existe.');
      transaction.update(ref, {
        'active': false,
        'archived': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'archive_service',
          entityType: 'service',
          entityId: id,
        ),
      );
    });
  }

  AdminUser _userFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final role = data['role'] as String? ?? 'customer';
    return AdminUser(
      uid: document.id,
      email: data['email'] as String? ?? '',
      displayName: data['displayName'] as String? ?? '',
      active: data['active'] != false,
      role: role,
      permissions: _rolePermissions[role] ?? const [],
      isCurrentUser: document.id == currentUserId,
      businessId: data['businessId'] as String? ?? '',
      requestedBusinessName: data['requestedBusinessName'] as String? ?? '',
    );
  }

  @override
  Future<List<Business>> listBusinesses() async {
    final snapshot = await _firestore.collection('businesses').get();
    final businesses = snapshot.docs
        .map((document) => businessFromMap(document.id, document.data()))
        .toList();
    businesses.sort(
      (left, right) =>
          left.name.toLowerCase().compareTo(right.name.toLowerCase()),
    );
    return businesses;
  }

  @override
  Future<void> saveBusiness({
    String? id,
    required String name,
    required String contactEmail,
    required bool active,
  }) async {
    final actorUid = _requireUserId();
    final normalizedName = name.trim();
    final normalizedEmail = contactEmail.trim();
    if (normalizedName.isEmpty || normalizedName.length > 120) {
      throw ArgumentError('Escribe el nombre del negocio (máximo 120).');
    }
    if (normalizedEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizedEmail)) {
      throw ArgumentError('El correo de contacto no es válido.');
    }
    final existing = await listBusinesses();
    final duplicated = existing.any(
      (business) =>
          business.id != id &&
          business.name.toLowerCase() == normalizedName.toLowerCase(),
    );
    if (duplicated) throw StateError('Ya existe un negocio con ese nombre.');

    final ref = _firestore.collection('businesses').doc(id);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final data = <String, Object?>{
        'name': normalizedName,
        'contactEmail': normalizedEmail,
        'active': active,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (id == null) {
        transaction.set(ref, {
          ...data,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        final snapshot = await transaction.get(ref);
        if (!snapshot.exists) throw StateError('El negocio ya no existe.');
        transaction.set(ref, {
          ...data,
          'createdAt': snapshot.data()?['createdAt'],
        });
      }
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: id == null ? 'create_business' : 'update_business',
          entityType: 'business',
          entityId: ref.id,
          details: {'name': normalizedName, 'active': active},
        ),
      );
    });
  }

  @override
  Future<void> setUserBusiness(String uid, String businessId) async {
    final actorUid = _requireUserId();
    if (uid == actorUid) {
      throw StateError('No puedes cambiar tu propio negocio.');
    }
    final ref = _profile(uid);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El usuario no existe.');
      transaction.update(ref, {
        'businessId': businessId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'set_user_business',
          entityType: 'user',
          entityId: uid,
          details: {'businessId': businessId},
        ),
      );
    });
  }

  @override
  Future<List<AdminUser>> listUsers() async {
    final snapshot = await _firestore.collection('userProfiles').get();
    final users = snapshot.docs.map(_userFromDocument).toList();
    users.sort((left, right) => left.email.compareTo(right.email));
    return users;
  }

  @override
  Future<List<AdminUser>> listProjectClients() async {
    final snapshot = await _firestore
        .collection('userProfiles')
        .where('role', isEqualTo: 'customer')
        .get();
    final users = snapshot.docs
        .map(_userFromDocument)
        .where((user) => user.active)
        .toList();
    users.sort((left, right) => left.email.compareTo(right.email));
    return users;
  }

  @override
  Future<void> setUserRole(String uid, String role) async {
    final actorUid = _requireUserId();
    if (uid == actorUid) {
      throw StateError('No puedes modificar tus propios privilegios.');
    }
    if (!_rolePermissions.containsKey(role)) {
      throw ArgumentError('Rol no válido.');
    }
    final ref = _profile(uid);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El usuario no existe.');
      transaction.update(ref, {
        'role': role,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'set_user_role',
          entityType: 'user',
          entityId: uid,
          details: {'role': role},
        ),
      );
    });
  }

  @override
  Future<void> setUserActive(String uid, bool active) async {
    final actorUid = _requireUserId();
    if (uid == actorUid) {
      throw StateError(
        'No puedes desactivar tu propio acceso desde este panel.',
      );
    }
    final ref = _profile(uid);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El usuario no existe.');
      transaction.update(ref, {
        'active': active,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'set_user_active',
          entityType: 'user',
          entityId: uid,
          details: {'active': active},
        ),
      );
    });
  }

  @override
  Future<List<AdminProject>> listProjects() async {
    final bookings = await _firestore
        .collection('bookings')
        .where('payment.status', isEqualTo: 'approved')
        .limit(100)
        .get();
    for (final booking in bookings.docs) {
      await _ensureProjectFromBooking(booking);
    }

    final snapshot = await _firestore
        .collection('projects')
        .orderBy('updatedAt', descending: true)
        .get();
    return snapshot.docs
        .map((document) => _projectFromMap(document.id, document.data()))
        .toList();
  }

  Future<void> _ensureProjectFromBooking(
    QueryDocumentSnapshot<Map<String, dynamic>> bookingSnapshot,
  ) async {
    final data = bookingSnapshot.data();
    final clientUid = data['userId'];
    if (data['payment'] is! Map ||
        (data['payment'] as Map)['status'] != 'approved' ||
        clientUid is! String ||
        clientUid.isEmpty) {
      return;
    }

    final projectRef = _firestore
        .collection('projects')
        .doc(bookingSnapshot.id);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final project = await transaction.get(projectRef);
      if (project.exists) return;
      final now = Timestamp.now();
      transaction.set(projectRef, {
        'bookingId': bookingSnapshot.id,
        'clientUid': clientUid,
        'title':
            (data['serviceTitles'] as List?)?.whereType<String>().join(', ') ??
            'Proyecto Reflexcam',
        'status': 'active',
        'currentPhaseId': 'phase_1',
        'progressBasisPoints': 0,
        'phases': _initialPhases(now),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: _requireUserId(),
          action: 'create_project_from_booking',
          entityType: 'project',
          entityId: bookingSnapshot.id,
        ),
      );
    });
  }

  List<Map<String, Object?>> _initialPhases(Timestamp now) => [
    for (var index = 0; index < standardPhaseTitles.length; index++)
      {
        'id': phaseIdAt(index),
        'title': standardPhaseTitles[index],
        'description': '',
        'order': index + 1,
        'status': index == 0 ? 'in_progress' : 'pending',
        'updatedAt': index == 0 ? now : null,
      },
  ];

  AdminProject _projectFromMap(String id, Map<String, dynamic> map) {
    final rawPhases = map['phases'] as List? ?? const <dynamic>[];
    return AdminProject(
      id: id,
      bookingId: map['bookingId'] as String? ?? '',
      clientUid: map['clientUid'] as String? ?? '',
      businessId: map['businessId'] as String? ?? '',
      title: map['title'] as String? ?? 'Proyecto Reflexcam',
      status: map['status'] as String? ?? 'active',
      currentPhaseId: map['currentPhaseId'] as String? ?? '',
      progressBasisPoints: map['progressBasisPoints'] as int?,
      phases: rawPhases.whereType<Map>().map((phase) {
        final data = Map<String, dynamic>.from(phase);
        return ProjectPhase(
          id: data['id'] as String? ?? '',
          title: data['title'] as String? ?? '',
          description: data['description'] as String? ?? '',
          order: (data['order'] as num?)?.toInt() ?? 0,
          status: data['status'] as String? ?? 'pending',
        );
      }).toList(),
    );
  }

  @override
  Future<void> uploadGalleryPhoto(AdminProject project, Uint8List image) async {
    final actorUid = _requireUserId();
    if (image.isEmpty || image.length > 900000) {
      throw ArgumentError('La foto supera el tamaño permitido.');
    }
    final photoRef = _firestore.collection('galleryPhotos').doc();
    final auditRef = _firestore.collection('auditLogs').doc();
    final batch = _firestore.batch();
    batch.set(photoRef, {
      'clientUid': project.clientUid,
      'projectId': project.id,
      'projectTitle': project.title,
      'category': 'Fotografía',
      'image': Blob(image),
      'authorUid': actorUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(
      auditRef,
      _auditData(
        actorUid: actorUid,
        action: 'upload_gallery_photo',
        entityType: 'project',
        entityId: project.id,
        details: {'photoId': photoRef.id, 'bytes': image.length},
      ),
    );
    await batch.commit();
  }

  @override
  Future<void> createProject({
    required String clientUid,
    required String title,
  }) async {
    final actorUid = _requireUserId();
    final normalizedTitle = title.trim();
    if (clientUid.isEmpty || normalizedTitle.isEmpty) {
      throw ArgumentError('Selecciona un cliente e ingresa el proyecto.');
    }

    final clientRef = _profile(clientUid);
    final projectRef = _firestore.collection('projects').doc();
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final client = await transaction.get(clientRef);
      if (!client.exists || client.data()?['role'] != 'customer') {
        throw StateError('El cliente seleccionado ya no está disponible.');
      }
      if (client.data()?['active'] == false) {
        throw StateError(
          'No se puede crear un proyecto para una cuenta inactiva.',
        );
      }
      final businessId = client.data()?['businessId'] as String? ?? '';
      if (businessId.isEmpty) {
        throw StateError(
          'Asigna un negocio al cliente antes de crear el proyecto.',
        );
      }
      final business = await transaction.get(
        _firestore.collection('businesses').doc(businessId),
      );
      if (!business.exists || business.data()?['active'] != true) {
        throw StateError('El negocio asignado no está activo.');
      }
      final now = Timestamp.now();
      transaction.set(projectRef, {
        'bookingId': '',
        'clientUid': clientUid,
        'businessId': businessId,
        'title': normalizedTitle,
        'status': 'active',
        'currentPhaseId': 'phase_1',
        'progressBasisPoints': 0,
        'phases': _initialPhases(now),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'create_manual_project',
          entityType: 'project',
          entityId: projectRef.id,
          details: {'clientUid': clientUid, 'title': normalizedTitle},
        ),
      );
    });
  }

  @override
  Future<void> assignProjectBusiness(
    String projectId,
    String businessId,
  ) async {
    final actorUid = _requireUserId();
    if (businessId.isEmpty) throw ArgumentError('Selecciona un negocio.');
    final projectRef = _firestore.collection('projects').doc(projectId);
    final businessRef = _firestore.collection('businesses').doc(businessId);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final projectSnapshot = await transaction.get(projectRef);
      final businessSnapshot = await transaction.get(businessRef);
      if (!projectSnapshot.exists) throw StateError('El proyecto no existe.');
      if (!businessSnapshot.exists ||
          businessSnapshot.data()?['active'] != true) {
        throw StateError('El negocio seleccionado no está activo.');
      }
      final project = projectSnapshot.data()!;
      final previousBusiness = project['businessId'] as String? ?? '';
      if (previousBusiness.isNotEmpty && previousBusiness != businessId) {
        throw StateError('El proyecto ya está asociado a otro negocio.');
      }
      final bookingId = project['bookingId'] as String? ?? '';
      DocumentReference<Map<String, dynamic>>? bookingRef;
      DocumentSnapshot<Map<String, dynamic>>? booking;
      if (bookingId.isNotEmpty) {
        bookingRef = _firestore.collection('bookings').doc(bookingId);
        booking = await transaction.get(bookingRef);
        if (!booking.exists ||
            booking.data()?['userId'] != project['clientUid']) {
          throw StateError('No se pudo verificar la reserva del proyecto.');
        }
        final bookingBusiness = booking.data()?['businessId'] as String? ?? '';
        if (bookingBusiness.isNotEmpty && bookingBusiness != businessId) {
          throw StateError('La reserva ya está asociada a otro negocio.');
        }
      }
      if (previousBusiness.isEmpty) {
        transaction.update(projectRef, {
          'businessId': businessId,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      if (bookingRef != null &&
          (booking!.data()?['businessId'] as String? ?? '').isEmpty) {
        transaction.update(bookingRef, {'businessId': businessId});
      }
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'assign_project_business',
          entityType: 'project',
          entityId: projectId,
          details: {'businessId': businessId},
        ),
      );
    });
  }

  @override
  Future<(AdminProject, List<ProjectHistoryEntry>)> getProjectHistory(
    String projectId,
  ) async {
    final projectRef = _firestore.collection('projects').doc(projectId);
    final projectSnapshot = await projectRef.get();
    if (!projectSnapshot.exists) throw StateError('El proyecto no existe.');
    final historySnapshot = await projectRef
        .collection('history')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    final project = _projectFromMap(
      projectSnapshot.id,
      projectSnapshot.data() ?? const <String, dynamic>{},
    );
    final history = historySnapshot.docs.map((document) {
      final data = document.data();
      return ProjectHistoryEntry(
        id: document.id,
        phaseId: data['phaseId'] as String? ?? '',
        phaseTitle: data['phaseTitle'] as String? ?? '',
        previousStatus: data['previousStatus'] as String? ?? 'pending',
        status: data['status'] as String? ?? 'pending',
        observation: data['observation'] as String? ?? '',
        actorUid: data['actorUid'] as String? ?? '',
      );
    }).toList();
    return (project, history);
  }

  @override
  Future<void> configureProjectPhases(
    String projectId,
    List<ProjectPhase> phases,
  ) async {
    final actorUid = _requireUserId();
    if (phases.isEmpty ||
        phases.length > 30 ||
        phases.any(
          (phase) =>
              phase.id.trim().isEmpty ||
              phase.title.trim().isEmpty ||
              phase.title.length > 180,
        ) ||
        phases.map((phase) => phase.id).toSet().length != phases.length) {
      throw ArgumentError('Revisa las fases del proyecto.');
    }

    final ref = _firestore.collection('projects').doc(projectId);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El proyecto no existe.');
      final project = snapshot.data()!;
      final oldPhases = (project['phases'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((phase) => Map<String, dynamic>.from(phase))
          .toList();
      final oldById = {
        for (final phase in oldPhases)
          if (phase['id'] is String) phase['id'] as String: phase,
      };
      final nextPhases = <Map<String, dynamic>>[
        for (var index = 0; index < phases.length; index++)
          () {
            final input = phases[index];
            final old = oldById[input.id];
            final oldStatus = old?['status'];
            return {
              'id': input.id.trim(),
              'title': input.title.trim(),
              'description': input.description.trim(),
              'order': index + 1,
              'status': oldStatus is String
                  ? oldStatus
                  : index == 0
                  ? 'in_progress'
                  : 'pending',
              'updatedAt':
                  old?['updatedAt'] ?? (index == 0 ? Timestamp.now() : null),
              if (old?['completedAt'] != null)
                'completedAt': old?['completedAt'],
            };
          }(),
      ];
      final previousCurrent = project['currentPhaseId'];
      var currentPhaseId =
          nextPhases.any(
            (phase) =>
                phase['id'] == previousCurrent &&
                phase['status'] != 'completed',
          )
          ? previousCurrent as String
          : nextPhases.firstWhere(
                  (phase) => phase['status'] != 'completed',
                  orElse: () => <String, dynamic>{},
                )['id']
                as String?;

      for (final phase in nextPhases) {
        if (phase['status'] == 'in_progress' && phase['id'] != currentPhaseId) {
          phase['status'] = 'pending';
          phase['updatedAt'] = Timestamp.now();
        }
      }
      if (currentPhaseId != null) {
        final current = nextPhases.firstWhere(
          (phase) => phase['id'] == currentPhaseId,
        );
        if (current['status'] != 'in_progress') {
          current['status'] = 'in_progress';
          current['updatedAt'] = Timestamp.now();
        }
      }
      final completed = nextPhases.every(
        (phase) => phase['status'] == 'completed',
      );
      transaction.update(ref, {
        'phases': nextPhases,
        'currentPhaseId': currentPhaseId ?? '',
        'status': completed ? 'completed' : 'active',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'configure_project_phases',
          entityType: 'project',
          entityId: projectId,
          details: {'count': phases.length},
        ),
      );
    });
  }

  @override
  Future<void> selectProjectPhase(
    String projectId,
    String phaseId,
    String observation, {
    required bool migrateLegacy,
  }) async {
    final actorUid = _requireUserId();
    final selectedIndex = standardPhaseIndex(phaseId);
    final note = observation.trim();
    if (selectedIndex < 0 || note.length > 2000) {
      throw ArgumentError('Revisa la fase y la observación.');
    }

    final ref = _firestore.collection('projects').doc(projectId);
    final auditRef = _firestore.collection('auditLogs').doc();
    final backupRef = ref.collection('timelineBackups').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El proyecto no existe.');
      final project = snapshot.data()!;
      final legacy = !project.containsKey('progressBasisPoints');
      if (legacy != migrateLegacy) {
        throw StateError(
          'El proyecto cambió. Actualiza la lista e inténtalo de nuevo.',
        );
      }
      final previous = (project['phases'] as List)
          .map((phase) => Map<String, dynamic>.from(phase as Map))
          .toList();
      if (!legacy &&
          (previous.length != standardPhaseTitles.length ||
              List.generate(
                previous.length,
                (index) => previous[index]['id'] == phaseIdAt(index),
              ).contains(false))) {
        throw StateError('Las fases del proyecto no son válidas.');
      }
      if (legacy) {
        transaction.set(backupRef, {
          'phases': previous,
          'currentPhaseId': project['currentPhaseId'],
          'status': project['status'],
          'actorUid': actorUid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      final now = Timestamp.now();
      final statuses = standardPhaseStatuses(selectedIndex);
      final phases = <Map<String, dynamic>>[];
      String? selectedHistoryId;
      for (var index = 0; index < standardPhaseTitles.length; index++) {
        final old = legacy ? null : previous[index];
        final oldStatus = old?['status'] as String? ?? 'pending';
        final nextStatus = statuses[index];
        final changed = oldStatus != nextStatus;
        phases.add({
          'id': phaseIdAt(index),
          'title': standardPhaseTitles[index],
          'description': '',
          'order': index + 1,
          'status': nextStatus,
          'updatedAt': changed ? now : old?['updatedAt'],
          if (nextStatus == 'completed')
            'completedAt': changed ? now : (old?['completedAt'] ?? now),
        });
        if (changed || (index == selectedIndex && note.isNotEmpty)) {
          final historyRef = ref.collection('history').doc();
          if (index == selectedIndex) selectedHistoryId = historyRef.id;
          transaction.set(historyRef, {
            'phaseId': phaseIdAt(index),
            'phaseTitle': standardPhaseTitles[index],
            'previousStatus': oldStatus,
            'status': nextStatus,
            'observation': index == selectedIndex ? note : '',
            'actorUid': actorUid,
            'auditId': auditRef.id,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }
      final progress = standardPhaseBasisPoints[selectedIndex];
      transaction.update(ref, {
        'phases': phases,
        'currentPhaseId': phaseId,
        'progressBasisPoints': progress,
        'lastAuditId': auditRef.id,
        'lastHistoryId': ?selectedHistoryId,
        if (legacy) 'timelineBackupId': backupRef.id,
        'status': selectedIndex == standardPhaseTitles.length - 1
            ? 'completed'
            : 'active',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: legacy ? 'migrate_project_timeline' : 'select_project_phase',
          entityType: 'project',
          entityId: projectId,
          details: {
            'phaseId': phaseId,
            'previousPhaseId': project['currentPhaseId'],
            'progressBasisPoints': progress,
            'observation': note,
            if (legacy) 'backupId': backupRef.id,
          },
        ),
      );
    });
  }

  @override
  Future<void> updateProjectPhase(
    String projectId,
    String phaseId,
    String status,
    String observation,
  ) async {
    final actorUid = _requireUserId();
    if (!{'pending', 'in_progress', 'completed'}.contains(status) ||
        observation.trim().length > 2000) {
      throw ArgumentError('Revisa el estado y la observación.');
    }

    final ref = _firestore.collection('projects').doc(projectId);
    final auditRef = _firestore.collection('auditLogs').doc();
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('El proyecto no existe.');
      final project = snapshot.data()!;
      final phases = (project['phases'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((phase) => Map<String, dynamic>.from(phase))
          .toList();
      final targetIndex = phases.indexWhere((phase) => phase['id'] == phaseId);
      if (targetIndex < 0) throw StateError('La fase no existe.');

      final now = Timestamp.now();
      final historyEntries = <Map<String, Object?>>[];
      void recordChange(
        Map<String, dynamic> phase,
        String oldStatus,
        String newStatus,
        String note,
      ) {
        if (oldStatus == newStatus && note.isEmpty) return;
        historyEntries.add({
          'phaseId': phase['id'] as String,
          'phaseTitle': phase['title'] as String? ?? '',
          'previousStatus': oldStatus,
          'status': newStatus,
          'observation': note,
          'actorUid': actorUid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      final target = phases[targetIndex];
      final previousStatus = target['status'] as String? ?? 'pending';
      target['status'] = status;
      target['updatedAt'] = now;
      if (status == 'completed') {
        target['completedAt'] = now;
      } else {
        target.remove('completedAt');
      }
      recordChange(target, previousStatus, status, observation.trim());

      var currentPhaseId = project['currentPhaseId'] as String? ?? '';
      if (status == 'in_progress') {
        for (var index = 0; index < phases.length; index++) {
          if (index == targetIndex ||
              phases[index]['status'] != 'in_progress') {
            continue;
          }
          final phase = phases[index];
          phase['status'] = 'pending';
          phase['updatedAt'] = now;
          recordChange(
            phase,
            'in_progress',
            'pending',
            'Se cambió la fase actual del proyecto.',
          );
        }
        currentPhaseId = phaseId;
      } else if (status == 'completed' || currentPhaseId == phaseId) {
        final nextIndex = status == 'completed'
            ? List<int>.generate(
                phases.length - targetIndex - 1,
                (index) => targetIndex + index + 1,
              ).firstWhere(
                (index) => phases[index]['status'] != 'completed',
                orElse: () => -1,
              )
            : -1;
        final fallbackIndex = nextIndex >= 0
            ? nextIndex
            : phases.indexWhere(
                (phase) =>
                    phase['id'] != phaseId && phase['status'] != 'completed',
              );
        if (fallbackIndex >= 0) {
          final next = phases[fallbackIndex];
          final oldStatus = next['status'] as String? ?? 'pending';
          next['status'] = 'in_progress';
          next['updatedAt'] = now;
          currentPhaseId = next['id'] as String;
          recordChange(
            next,
            oldStatus,
            'in_progress',
            'Fase iniciada automáticamente.',
          );
        } else {
          currentPhaseId = phaseId;
        }
      }

      final completed = phases.every((phase) => phase['status'] == 'completed');
      transaction.update(ref, {
        'phases': phases,
        'currentPhaseId': currentPhaseId,
        'status': completed ? 'completed' : 'active',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      for (final entry in historyEntries) {
        transaction.set(ref.collection('history').doc(), entry);
      }
      transaction.set(
        auditRef,
        _auditData(
          actorUid: actorUid,
          action: 'update_project_phase',
          entityType: 'project',
          entityId: projectId,
          details: {
            'phaseId': phaseId,
            'status': status,
            'observation': observation.trim(),
          },
        ),
      );
    });
  }

  @override
  Stream<List<AdminService>> watchActiveServices() {
    return _firestore
        .collection('services')
        .where('active', isEqualTo: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(AdminService.fromDocument).toList(),
        );
  }
}
