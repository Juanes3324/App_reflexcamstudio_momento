import 'package:cloud_firestore/cloud_firestore.dart';

import 'project_timeline.dart';

class ClientProjectSummary {
  const ClientProjectSummary({
    required this.title,
    required this.currentPhase,
    required this.completedPhases,
    required this.totalPhases,
    this.id = '',
    this.phases = const [],
    this.status = 'active',
    this.progressBasisPoints,
  });

  final String id;
  final String title;
  final String currentPhase;
  final int completedPhases;
  final int totalPhases;
  final List<ClientProjectPhase> phases;
  final String status;
  final int? progressBasisPoints;

  int get displayBasisPoints =>
      progressBasisPoints ??
      (totalPhases == 0 ? 0 : (completedPhases * 10000 / totalPhases).round());
  double get progress => displayBasisPoints / 10000;
  String get progressLabel => formatProgress(displayBasisPoints);
}

class ClientProjectPhase {
  const ClientProjectPhase({
    required this.title,
    required this.status,
    required this.isCurrent,
  });

  final String title;
  final String status;
  final bool isCurrent;
}

abstract interface class ClientProjectRepository {
  Stream<List<ClientProjectSummary>> watchProjects(String businessId);
}

ClientProjectSummary clientProjectFromMap(
  Map<String, dynamic> data, {
  String id = '',
}) {
  final phases = (data['phases'] as List).cast<Map>();
  final currentId = data['currentPhaseId'] as String;
  final current = phases.where((phase) => phase['id'] == currentId);
  final ordered = phases.asMap().entries.toList()
    ..sort((a, b) {
      final aOrder = (a.value['order'] as num?)?.toInt() ?? a.key;
      final bOrder = (b.value['order'] as num?)?.toInt() ?? b.key;
      final order = aOrder.compareTo(bOrder);
      return order != 0 ? order : a.key.compareTo(b.key);
    });
  return ClientProjectSummary(
    id: id,
    title: data['title'] as String,
    status: data['status'] as String? ?? 'active',
    currentPhase: current.isEmpty
        ? (data['status'] == 'completed'
              ? 'Proyecto finalizado'
              : 'Sin fase actual')
        : current.first['title'] as String,
    completedPhases: phases
        .where((phase) => phase['status'] == 'completed')
        .length,
    totalPhases: phases.length,
    phases: [
      for (final entry in ordered)
        ClientProjectPhase(
          title: entry.value['title'] as String,
          status: entry.value['status'] as String,
          isCurrent: entry.value['id'] == currentId,
        ),
    ],
    progressBasisPoints: data['progressBasisPoints'] as int?,
  );
}

class FirebaseClientProjectRepository implements ClientProjectRepository {
  FirebaseClientProjectRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Stream<List<ClientProjectSummary>> watchProjects(
    String businessId,
  ) => _firestore
      .collection('projects')
      .where('businessId', isEqualTo: businessId)
      .snapshots()
      .map((snapshot) {
        final projects = snapshot.docs.toList()
          ..sort((a, b) {
            final aTime =
                (a.data()['updatedAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                0;
            final bTime =
                (b.data()['updatedAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                0;
            final timeOrder = bTime.compareTo(aTime);
            return timeOrder != 0 ? timeOrder : a.id.compareTo(b.id);
          });
        return projects
            .map(
              (project) => clientProjectFromMap(project.data(), id: project.id),
            )
            .toList();
      });
}
