import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthUser {
  const AuthUser({required this.uid, this.email});

  final String uid;
  final String? email;
}

class ProfileSetupException implements Exception {
  const ProfileSetupException(this.cause);
  final Object cause;
}

abstract interface class AuthService {
  AuthUser? get currentUser;
  Stream<AuthUser?> get authStateChanges;

  Future<void> signIn(String email, String password);
  Future<void> createAccount(
    String email,
    String password,
    String businessName,
  );
  Future<void> sendPasswordResetEmail(String email);
  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  Completer<void>? _registration;

  Future<void> _ensureUserProfile(
    User user, {
    String? requestedBusinessName,
  }) async {
    final ref = _firestore.collection('userProfiles').doc(user.uid);
    var active = true;
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) {
        transaction.set(ref, {
          if (user.email != null) 'email': user.email!,
          'displayName': user.displayName ?? '',
          'requestedBusinessName': ?requestedBusinessName,
          'role': 'customer',
          'active': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      final data = snapshot.data() ?? const <String, dynamic>{};
      active = data['active'] != false;
      if (!active) return;
      final updates = <String, Object?>{};
      if (user.email != null && data['email'] != user.email) {
        updates['email'] = user.email;
      }
      if (user.displayName != null &&
          user.displayName!.isNotEmpty &&
          data['displayName'] != user.displayName) {
        updates['displayName'] = user.displayName;
      }
      if (updates.isNotEmpty) {
        updates['updatedAt'] = FieldValue.serverTimestamp();
        transaction.update(ref, updates);
      }
    });

    if (!active) {
      await _auth.signOut();
      throw FirebaseAuthException(
        code: 'user-disabled',
        message: 'El acceso a esta cuenta fue desactivado por administración.',
      );
    }
  }

  AuthUser? _toAuthUser(User? user) {
    if (user == null) return null;
    return AuthUser(uid: user.uid, email: user.email);
  }

  @override
  AuthUser? get currentUser => _toAuthUser(_auth.currentUser);

  @override
  Stream<AuthUser?> get authStateChanges =>
      _auth.authStateChanges().asyncMap((_) async {
        final registration = _registration;
        if (registration != null) {
          await registration.future;
          return _toAuthUser(_auth.currentUser);
        }
        return _toAuthUser(_auth.currentUser);
      });

  @override
  Future<void> signIn(String email, String password) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No se pudo identificar la cuenta autenticada.',
      );
    }
    await _ensureUserProfile(user);
  }

  @override
  Future<void> createAccount(
    String email,
    String password,
    String businessName,
  ) async {
    final name = businessName.trim();
    if (name.isEmpty || name.length > 120) {
      throw ArgumentError(
        'Ingresa el nombre del negocio (máximo 120 caracteres).',
      );
    }
    final registration = Completer<void>();
    _registration = registration;
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-not-found',
          message: 'No se pudo identificar la cuenta creada.',
        );
      }
      try {
        await _ensureUserProfile(user, requestedBusinessName: name);
      } catch (error) {
        await _auth.signOut();
        throw ProfileSetupException(error);
      }
    } finally {
      _registration = null;
      registration.complete();
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
