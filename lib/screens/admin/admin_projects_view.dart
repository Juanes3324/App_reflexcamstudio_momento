import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/admin_repository.dart';
import '../../services/image_compressor.dart';
import '../../services/project_timeline.dart';
import '../../services/video_gallery_service.dart';
import '../../theme.dart';
import '../../widgets/reflex_widgets.dart';
import 'admin_dashboard_screen.dart';

class AdminProjectsView extends StatefulWidget {
  const AdminProjectsView({required this.repository, super.key});

  final AdminRepository repository;

  @override
  State<AdminProjectsView> createState() => _AdminProjectsViewState();
}

class _AdminProjectsViewState extends State<AdminProjectsView> {
  String _query = '';
  late Future<List<AdminProject>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.listProjects();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = widget.repository.listProjects();
    });
  }

  Future<void> _createProject() async {
    List<AdminUser> clients;
    try {
      clients = await widget.repository.listProjectClients();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron cargar los clientes: $error')),
      );
      return;
    }
    if (clients.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aún no hay clientes activos registrados en la app.'),
        ),
      );
      return;
    }
    if (!mounted) return;

    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _CreateProjectDialog(clients: clients),
    );
    if (result == null || !mounted) return;

    try {
      await widget.repository.createProject(
        clientUid: result.$1,
        title: result.$2,
      );
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proyecto creado con sus fases iniciales.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo crear el proyecto: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              hintText: 'Buscar proyecto...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: SizedBox(
            width: double.infinity,
            child: PrimaryButton(
              label: 'NUEVO PROYECTO',
              onPressed: _createProject,
              height: 44,
              icon: Icons.add_rounded,
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<AdminProject>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(color: ReflexColors.orange),
                );
              }
              if (snapshot.hasError) {
                return AdminErrorView(
                  message: 'No se pudieron cargar los proyectos.',
                  detail: snapshot.error.toString(),
                  onRetry: _reload,
                );
              }
              final query = _query.trim().toLowerCase();
              final projects = (snapshot.data ?? []).where((project) {
                return query.isEmpty ||
                    project.title.toLowerCase().contains(query) ||
                    project.id.toLowerCase().contains(query) ||
                    project.clientUid.toLowerCase().contains(query);
              }).toList();
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  children: [
                    if (projects.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Text(
                          'No hay proyectos pagados disponibles.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: ReflexColors.muted),
                        ),
                      )
                    else
                      for (final project in projects) ...[
                        _ProjectCard(
                          key: ValueKey(project.id),
                          repository: widget.repository,
                          project: project,
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CreateProjectDialog extends StatefulWidget {
  const _CreateProjectDialog({required this.clients});

  final List<AdminUser> clients;

  @override
  State<_CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<_CreateProjectDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  late String _clientUid = widget.clients.first.uid;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nuevo proyecto'),
    content: SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _clientUid,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Cliente'),
              items: [
                for (final client in widget.clients)
                  DropdownMenuItem(
                    value: client.uid,
                    child: Text(
                      client.displayName.isEmpty
                          ? client.email
                          : client.displayName,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (uid) {
                if (uid != null) setState(() => _clientUid = uid);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              maxLength: 180,
              decoration: const InputDecoration(
                labelText: 'Nombre del trabajo o proyecto',
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Ingresa el nombre del proyecto'
                  : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_formKey.currentState!.validate()) {
            Navigator.pop(context, (_clientUid, _title.text.trim()));
          }
        },
        child: const Text('Crear'),
      ),
    ],
  );
}

class _ProjectCard extends StatefulWidget {
  const _ProjectCard({
    required this.repository,
    required this.project,
    super.key,
  });

  final AdminRepository repository;
  final AdminProject project;

  @override
  State<_ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<_ProjectCard> {
  late AdminProject _project;
  bool _expanded = false;
  bool _updating = false;
  bool _uploading = false;
  double? _videoProgress;
  final _observation = TextEditingController();

  @override
  void initState() {
    super.initState();
    _project = widget.project;
  }

  @override
  void didUpdateWidget(covariant _ProjectCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project != widget.project) _project = widget.project;
  }

  @override
  void dispose() {
    _observation.dispose();
    super.dispose();
  }

  Future<void> _refreshProject() async {
    final result = await widget.repository.getProjectHistory(_project.id);
    if (!mounted) return;
    setState(() => _project = result.$1);
  }

  Future<void> _selectPhase(
    String phaseId, {
    required bool migrateLegacy,
  }) async {
    setState(() => _updating = true);
    try {
      await widget.repository.selectProjectPhase(
        _project.id,
        phaseId,
        _observation.text.trim(),
        migrateLegacy: migrateLegacy,
      );
      _observation.clear();
      await _refreshProject();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fase del proyecto actualizada.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo actualizar la fase: $error')),
      );
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _migrateProject() async {
    final phaseId = await showDialog<String>(
      context: context,
      builder: (_) => const _MigrateTimelineDialog(),
    );
    if (phaseId == null || !mounted) return;
    await _selectPhase(phaseId, migrateLegacy: true);
  }

  Future<void> _assignBusiness() async {
    try {
      final businesses = (await widget.repository.listBusinesses())
          .where((business) => business.active)
          .toList();
      if (!mounted) return;
      if (businesses.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No hay negocios activos disponibles.')),
        );
        return;
      }
      String? selectedId;
      final businessId = await showDialog<String>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('Asignar negocio'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Confirma el negocio al que pertenecen este proyecto, su reserva y todas sus fotos. Esta asignación no se puede cambiar desde la app.',
                ),
                DropdownButtonFormField<String>(
                  initialValue: selectedId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Negocio'),
                  items: [
                    for (final business in businesses)
                      DropdownMenuItem(
                        value: business.id,
                        child: Text(
                          business.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => update(() => selectedId = value),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: selectedId == null
                    ? null
                    : () => Navigator.pop(context, selectedId),
                child: const Text('Confirmar'),
              ),
            ],
          ),
        ),
      );
      if (businessId == null || !mounted) return;
      setState(() => _updating = true);
      await widget.repository.assignProjectBusiness(_project.id, businessId);
      await _refreshProject();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Negocio asignado al proyecto.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo asignar el negocio: $error')),
      );
    } finally {
      if (mounted && _updating) setState(() => _updating = false);
    }
  }

  Future<void> _uploadPhotos() async {
    final picked = await ImagePicker().pickMultiImage(limit: 10);
    if (picked.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    var uploaded = 0;
    String? failure;
    for (final file in picked) {
      try {
        final bytes = await compressPhoto(await file.readAsBytes());
        await widget.repository.uploadGalleryPhoto(_project, bytes);
        uploaded++;
      } catch (error) {
        failure = error is FormatException ? error.message : '$error';
      }
    }
    if (!mounted) return;
    setState(() => _uploading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failure == null
              ? '$uploaded foto(s) publicadas en la galería del cliente.'
              : '$uploaded de ${picked.length} fotos subidas. Error: $failure',
        ),
      ),
    );
  }

  Future<void> _uploadVideo() async {
    VideoGalleryService? service;
    try {
      service = VideoGalleryService.fromEnvironment();
      if (_project.businessId.isEmpty) {
        throw StateError('Asigna un negocio antes de subir videos.');
      }
      setState(() => _uploading = true);
      final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      setState(() {
        _videoProgress = 0;
      });
      await service.upload(
        _project,
        file,
        onProgress: (progress) {
          if (mounted) setState(() => _videoProgress = progress);
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Video publicado en la galería.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo publicar el video: $error')),
      );
    } finally {
      service?.close();
      if (mounted) {
        setState(() {
          _uploading = false;
          _videoProgress = null;
        });
      }
    }
  }

  Future<void> _showHistory() async {
    try {
      final result = await widget.repository.getProjectHistory(_project.id);
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: ReflexColors.surface,
        builder: (_) =>
            _ProjectHistoryView(project: result.$1, history: result.$2),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cargar el historial: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final completed = _project.phases
        .where((phase) => phase.status == 'completed')
        .length;
    final basisPoints =
        _project.progressBasisPoints ??
        (_project.phases.isEmpty
            ? 0
            : (completed * 10000 / _project.phases.length).round());
    final progress = basisPoints / 10000;
    final legacy = _project.progressBasisPoints == null;
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _project.title,
                  style: const TextStyle(
                    color: ReflexColors.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Subir fotos a la galería',
                onPressed: _uploading ? null : _uploadPhotos,
                icon: _uploading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined),
              ),
              IconButton(
                tooltip: 'Subir video a la galería',
                onPressed: _uploading ? null : _uploadVideo,
                icon: const Icon(Icons.video_call_outlined),
              ),
              IconButton(
                tooltip: 'Ver historial',
                onPressed: _showHistory,
                icon: const Icon(Icons.history_rounded),
              ),
              if (_videoProgress != null)
                Text(
                  'Subiendo video: ${(_videoProgress! * 100).round()} %',
                  style: const TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 11,
                  ),
                ),
              IconButton(
                tooltip: _expanded ? 'Contraer' : 'Expandir',
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                ),
              ),
            ],
          ),
          Text(
            'Cliente: ${_project.clientUid}',
            style: const TextStyle(color: ReflexColors.muted, fontSize: 11),
          ),
          if (_project.businessId.isEmpty) ...[
            const Text(
              'Pendiente de asignar a un negocio; el cliente no puede verlo.',
              style: TextStyle(color: ReflexColors.muted, fontSize: 11),
            ),
            TextButton(
              onPressed: _updating ? null : _assignBusiness,
              child: const Text('ASIGNAR NEGOCIO'),
            ),
          ],
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: ReflexColors.line,
              valueColor: const AlwaysStoppedAnimation<Color>(
                ReflexColors.orange,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${formatProgress(basisPoints)} · ${_project.status.toUpperCase()}',
            style: const TextStyle(
              color: ReflexColors.orangeLight,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 12),
            if (legacy) ...[
              const Text(
                'Este proyecto usa fases anteriores. Revísalas y elige una fase para convertirlo; se conservará una copia y el historial.',
                style: TextStyle(color: ReflexColors.muted, fontSize: 12),
              ),
              TextButton(
                onPressed: _updating ? null : _migrateProject,
                child: const Text('CONVERTIR A 8 FASES'),
              ),
            ],
            TextField(
              controller: _observation,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observación para la actualización',
              ),
            ),
            const SizedBox(height: 10),
            for (final phase in _project.phases) ...[
              _PhaseRow(
                phase: phase,
                updating: _updating,
                onSelect: legacy
                    ? null
                    : () => _selectPhase(phase.id, migrateLegacy: false),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _MigrateTimelineDialog extends StatefulWidget {
  const _MigrateTimelineDialog();

  @override
  State<_MigrateTimelineDialog> createState() => _MigrateTimelineDialogState();
}

class _MigrateTimelineDialogState extends State<_MigrateTimelineDialog> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Convertir fases del proyecto'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Selecciona la fase actual. Se conservarán el historial y una copia de las fases anteriores.',
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _selectedIndex,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Fase actual'),
          items: [
            for (var index = 0; index < standardPhaseTitles.length; index++)
              DropdownMenuItem(
                value: index,
                child: Text(
                  '${standardPhaseTitles[index]} · ${formatProgress(standardPhaseBasisPoints[index])}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) => setState(() => _selectedIndex = value),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _selectedIndex == null
            ? null
            : () => Navigator.pop(context, phaseIdAt(_selectedIndex!)),
        child: const Text('Convertir'),
      ),
    ],
  );
}

class _PhaseRow extends StatelessWidget {
  const _PhaseRow({
    required this.phase,
    required this.updating,
    required this.onSelect,
  });

  final ProjectPhase phase;
  final bool updating;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final color = switch (phase.status) {
      'completed' => ReflexColors.success,
      'in_progress' => ReflexColors.orange,
      _ => ReflexColors.muted,
    };
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ReflexColors.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ReflexColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                phase.status == 'completed'
                    ? Icons.check_circle_outline_rounded
                    : phase.status == 'in_progress'
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: color,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  phase.title,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (phase.description.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              phase.description,
              style: const TextStyle(color: ReflexColors.muted, fontSize: 12),
            ),
          ],
          if (onSelect != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: updating ? null : onSelect,
              child: const Text('SELECCIONAR FASE'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProjectHistoryView extends StatelessWidget {
  const _ProjectHistoryView({required this.project, required this.history});

  final AdminProject project;
  final List<ProjectHistoryEntry> history;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Historial · ${project.title}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: history.isEmpty
                ? const Center(
                    child: Text(
                      'Todavía no hay cambios registrados.',
                      style: TextStyle(color: ReflexColors.muted),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      for (final entry in history) ...[
                        SurfaceCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.phaseTitle,
                                style: const TextStyle(
                                  color: ReflexColors.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${entry.previousStatus} → ${entry.status}',
                                style: const TextStyle(
                                  color: ReflexColors.orangeLight,
                                  fontSize: 12,
                                ),
                              ),
                              if (entry.observation.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Text(
                                  entry.observation,
                                  style: const TextStyle(
                                    color: ReflexColors.muted,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 7),
                              Text(
                                'Responsable: ${entry.actorUid}',
                                style: const TextStyle(
                                  color: ReflexColors.muted,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
