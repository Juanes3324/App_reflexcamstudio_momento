import 'package:flutter/material.dart';

import '../theme.dart';
import '../services/client_project_repository.dart';
import '../widgets/reflex_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.onBook,
    required this.onProject,
    required this.projectStream,
    required this.onRetryProject,
    this.businessName,
    this.businessPending = false,
    super.key,
  });

  final VoidCallback onBook;
  final VoidCallback onProject;
  final String? businessName;
  final bool businessPending;
  final Stream<List<ClientProjectSummary>> projectStream;
  final VoidCallback onRetryProject;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ClientProjectSummary>>(
      stream: projectStream,
      builder: (context, snapshot) {
        final projects = snapshot.data ?? const <ClientProjectSummary>[];
        final loading = snapshot.connectionState == ConnectionState.waiting;
        return CustomScrollView(
          key: const PageStorageKey('home-screen'),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: ReflexColors.surfaceRaised,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: ReflexColors.line),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Image.asset(
                            'assets/images/reflexcam_logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'REFLEXCAM',
                          style: TextStyle(
                            color: ReflexColors.text,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          'STUDIO',
                          style: TextStyle(
                            color: ReflexColors.muted,
                            letterSpacing: 2.1,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Notificaciones',
                      onPressed: () => ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Las notificaciones aún no están disponibles.',
                            ),
                          ),
                        ),
                      icon: const Icon(
                        Icons.notifications_none_rounded,
                        color: ReflexColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 13, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Bienvenido a ReflexCam Studio'),
                    const SizedBox(height: 7),
                    Text(
                      businessName == null ? 'Hola' : 'Hola, $businessName',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      businessPending
                          ? 'Tu negocio está pendiente de aprobación por Reflexcam.'
                          : 'Tu próxima gran imagen empieza aquí.',
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (snapshot.hasError)
                      SurfaceCard(
                        child: Column(
                          children: [
                            const Text('No se pudieron cargar tus proyectos.'),
                            TextButton(
                              onPressed: onRetryProject,
                              child: const Text('Intentar de nuevo'),
                            ),
                          ],
                        ),
                      )
                    else if (loading)
                      const Center(child: CircularProgressIndicator())
                    else
                      _ProjectTimelineCard(
                        project: projects.isEmpty ? null : projects.first,
                      ),
                    const SizedBox(height: 14),
                    PrimaryButton(
                      label: '+ AGENDAR SESIÓN',
                      onPressed: onBook,
                      icon: null,
                      height: 54,
                    ),
                    const SizedBox(height: 17),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tus proyectos',
                            style: const TextStyle(
                              color: ReflexColors.text,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('home-portfolio'),
                          onPressed: onProject,
                          style: TextButton.styleFrom(
                            foregroundColor: ReflexColors.orangeLight,
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text(
                            'PORTAFOLIO →',
                            style: TextStyle(
                              color: ReflexColors.orangeLight,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
              sliver: snapshot.hasError || loading
                  ? const SliverToBoxAdapter(child: SizedBox.shrink())
                  : projects.isEmpty
                  ? const SliverToBoxAdapter(
                      child: Text(
                        'Aún no tienes proyectos asignados.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: ReflexColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : SliverList.separated(
                      itemCount: projects.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 14),
                      itemBuilder: (context, index) => ClientCardEntrance(
                        child: _ClientProjectCard(project: projects[index]),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ProjectTimelineCard extends StatefulWidget {
  const _ProjectTimelineCard({required this.project});

  final ClientProjectSummary? project;

  @override
  State<_ProjectTimelineCard> createState() => _ProjectTimelineCardState();
}

class _ProjectTimelineCardState extends State<_ProjectTimelineCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _ProjectTimelineCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project?.id != widget.project?.id) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    return ClientCardEntrance(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF211F20), Color(0xFF1A191B)],
          ),
          border: Border.all(color: ReflexColors.line),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const TagPill('Progreso del proyecto'),
            const SizedBox(height: 14),
            Text(
              project?.title ?? 'Sin proyectos asignados',
              style: const TextStyle(
                color: ReflexColors.text,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            if (project == null)
              const Text(
                'Reflexcam te informará cuando tengas un proyecto.',
                style: TextStyle(color: ReflexColors.muted, fontSize: 14),
              )
            else
              Semantics(
                expanded: _expanded,
                child: OutlinedButton(
                  key: const ValueKey('project-phase-button'),
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ReflexColors.orangeLight,
                    side: const BorderSide(color: ReflexColors.line),
                    alignment: Alignment.centerLeft,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text('Fase actual: ${project.currentPhase}'),
                      ),
                      const SizedBox(width: 8),
                      Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Progreso',
                    style: TextStyle(color: ReflexColors.muted, fontSize: 13),
                  ),
                ),
                Text(
                  project?.progressLabel ?? '0%',
                  style: const TextStyle(
                    color: ReflexColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: project?.progress ?? 0),
                duration: ClientMotionScope.enabledOf(context)
                    ? const Duration(milliseconds: 450)
                    : Duration.zero,
                curve: Curves.easeOutCubic,
                builder: (context, progress, child) => LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: ReflexColors.line,
                  valueColor: const AlwaysStoppedAnimation(ReflexColors.orange),
                ),
              ),
            ),
            if (project != null && _expanded) ...[
              const SizedBox(height: 16),
              const Text(
                'Fases del proyecto',
                style: TextStyle(
                  color: ReflexColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (project.phases.isEmpty)
                const Text(
                  'No hay fases disponibles.',
                  style: TextStyle(color: ReflexColors.muted),
                )
              else
                for (final phase in project.phases) _PhaseRow(phase: phase),
            ],
          ],
        ),
      ),
    );
  }
}

class _PhaseRow extends StatelessWidget {
  const _PhaseRow({required this.phase});

  final ClientProjectPhase phase;

  @override
  Widget build(BuildContext context) {
    final status = switch (phase.status) {
      'completed' => 'Completada',
      'in_progress' => 'En proceso',
      'pending' => 'Pendiente',
      _ => 'Estado: ${phase.status}',
    };
    final color = phase.isCurrent
        ? ReflexColors.orangeLight
        : ReflexColors.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            phase.status == 'completed'
                ? Icons.check_circle_outline
                : phase.isCurrent
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  phase.title,
                  style: const TextStyle(color: ReflexColors.text),
                ),
                Text(
                  phase.isCurrent ? '$status · Fase actual' : status,
                  style: TextStyle(color: color, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientProjectCard extends StatelessWidget {
  const _ClientProjectCard({required this.project});

  final ClientProjectSummary project;

  @override
  Widget build(BuildContext context) {
    final status = switch (project.status) {
      'active' => 'En ejecución',
      'completed' => 'Finalizado',
      _ => 'Estado: ${project.status}',
    };
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            project.title,
            style: const TextStyle(
              color: ReflexColors.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Fase actual: ${project.currentPhase}',
            style: const TextStyle(color: ReflexColors.muted, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  status,
                  style: const TextStyle(color: ReflexColors.muted),
                ),
              ),
              Text(
                project.progressLabel,
                style: const TextStyle(color: ReflexColors.orangeLight),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
