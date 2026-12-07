import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/reflex_widgets.dart';
import '../widgets/service_video_preview.dart';
import '../services/admin_repository.dart';

class ServicesScreen extends StatefulWidget {
  const ServicesScreen({
    required this.onBook,
    required this.onBack,
    required this.repository,
    super.key,
  });

  final VoidCallback onBook;
  final VoidCallback onBack;
  final AdminRepository repository;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      key: const PageStorageKey('services-screen'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                _HeaderButton(
                  icon: Icons.arrow_back_rounded,
                  label: 'Volver',
                  onPressed: widget.onBack,
                ),
                const SizedBox(width: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: Image.asset(
                    'assets/images/reflexcam_logo.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'REFLEXCAM',
                        style: TextStyle(
                          color: ReflexColors.orange,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        'SERVICIOS',
                        style: TextStyle(
                          color: ReflexColors.text,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          height: 1.05,
                        ),
                      ),
                    ],
                  ),
                ),
                _HeaderButton(
                  icon: Icons.notifications_none_rounded,
                  label: 'Notificaciones',
                  onPressed: () => ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Las notificaciones aún no están disponibles.',
                        ),
                      ),
                    ),
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 34, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PRODUCCIÓN AUDIOVISUAL',
                  style: TextStyle(
                    color: ReflexColors.orange,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.6,
                  ),
                ),
                SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Catálogo de Servicios',
                    softWrap: false,
                    style: TextStyle(
                      color: ReflexColors.text,
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.2,
                      height: 1.1,
                    ),
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Soluciones técnicas y artísticas de alta fidelidad cinematográfica en fotografía fija, cinematografía digital y diseño gráfico.',
                  style: TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 18,
                    height: 1.65,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Buscar servicio...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'Filtros',
                  onPressed: () => ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Mostrando todos los servicios.'),
                      ),
                    ),
                  icon: const Icon(Icons.tune_rounded),
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          sliver: StreamBuilder<List<AdminService>>(
            stream: widget.repository.watchActiveServices(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 38),
                    child: Text(
                      'No se pudieron cargar los servicios.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ReflexColors.muted),
                    ),
                  ),
                );
              }
              if (snapshot.connectionState != ConnectionState.active &&
                  snapshot.connectionState != ConnectionState.done) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 38),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: ReflexColors.orange,
                      ),
                    ),
                  ),
                );
              }
              final query = _query.trim().toLowerCase();
              final filteredServices = (snapshot.data ?? []).where((service) {
                return query.isEmpty ||
                    service.title.toLowerCase().contains(query) ||
                    service.category.toLowerCase().contains(query);
              }).toList();
              if (filteredServices.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 38),
                    child: Text(
                      query.isEmpty
                          ? 'El catálogo aún no tiene servicios publicados.'
                          : 'No encontramos servicios para esa búsqueda.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 14,
                      ),
                    ),
                  ),
                );
              }
              return SliverList.separated(
                itemCount: filteredServices.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 15),
                itemBuilder: (context, index) => _ServiceCard(
                  service: filteredServices[index],
                  onBook: widget.onBook,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: label,
      style: IconButton.styleFrom(
        backgroundColor: ReflexColors.surface,
        foregroundColor: ReflexColors.text,
        fixedSize: const Size(54, 54),
      ),
      icon: Icon(icon, size: 25),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.onBook});

  final AdminService service;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (service.hasPromotionalVideo)
            ServiceVideoPreview(category: service.category)
          else
            PhotoCover(
              url: service.imageUrl,
              assetPath: service.coverAsset,
              height: 164,
              overlay: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: TagPill(service.category),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 12, 5, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    service.title,
                    style: const TextStyle(
                      color: ReflexColors.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Desde \$${service.price}',
                  style: const TextStyle(
                    color: ReflexColors.orangeLight,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 7, 5, 0),
            child: Text(
              service.description,
              style: const TextStyle(
                color: ReflexColors.muted,
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 12, 5, 2),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_outlined,
                  color: ReflexColors.orangeLight,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    service.deliverable.isEmpty
                        ? 'Entregable por confirmar'
                        : service.deliverable,
                    style: const TextStyle(
                      color: ReflexColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onBook,
                  child: const Text(
                    'Ver detalle  ›',
                    style: TextStyle(
                      color: ReflexColors.orangeLight,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
