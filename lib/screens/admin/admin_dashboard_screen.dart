import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/admin_repository.dart';
import '../../services/service_request_repository.dart';
import '../service_requests_view.dart';
import '../../theme.dart';
import '../../widgets/reflex_widgets.dart';
import 'admin_businesses_view.dart';
import 'admin_projects_view.dart';
import 'admin_services_view.dart';
import 'admin_users_view.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    required this.repository,
    required this.onSignOut,
    this.serviceRequestRepository,
    this.calendarConnected = false,
    super.key,
  });

  final AdminRepository repository;
  final Future<void> Function() onSignOut;
  final ServiceRequestRepository? serviceRequestRepository;
  final bool calendarConnected;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late Future<AdminContext> _contextFuture;
  TabController? _tabs;

  @override
  void initState() {
    super.initState();
    _contextFuture = widget.repository.getContext();
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  void _reloadContext() {
    setState(() {
      _contextFuture = widget.repository.getContext();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AdminContext>(
      future: _contextFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: ReflexColors.orange),
          );
        }
        if (snapshot.hasError) {
          return AdminErrorView(
            message: 'No se pudo verificar el acceso administrativo.',
            detail: snapshot.error.toString(),
            onRetry: _reloadContext,
          );
        }
        final data = snapshot.data!;
        if (!data.isAdmin) {
          return _BootstrapView(
            repository: widget.repository,
            onBootstrapped: _reloadContext,
          );
        }

        final tabs = <Tab>[];
        final views = <Widget>[];
        if (data.permissions.contains('services.manage')) {
          tabs.add(const Tab(text: 'Servicios'));
          views.add(AdminServicesView(repository: widget.repository));
        }
        if (data.permissions.contains('users.manage')) {
          tabs.add(const Tab(text: 'Negocios'));
          views.add(AdminBusinessesView(repository: widget.repository));
          tabs.add(const Tab(text: 'Usuarios'));
          views.add(AdminUsersView(repository: widget.repository));
        }
        if (data.permissions.contains('projects.manage')) {
          if (widget.serviceRequestRepository != null) {
            tabs.add(const Tab(text: 'Solicitudes'));
            views.add(
              ServiceRequestsView(
                repository: widget.serviceRequestRepository!,
                isAdmin: true,
                calendarConnected: widget.calendarConnected,
                adminRepository: widget.repository,
              ),
            );
          }
          tabs.add(const Tab(text: 'Proyectos'));
          views.add(AdminProjectsView(repository: widget.repository));
        }
        if (tabs.isEmpty) {
          return const Center(
            child: Text(
              'Tu cuenta no tiene permisos administrativos asignados.',
              textAlign: TextAlign.center,
              style: TextStyle(color: ReflexColors.muted),
            ),
          );
        }
        _tabs ??= TabController(length: tabs.length, vsync: this);

        return Column(
          children: [
            ScreenHeader(
              eyebrow: 'Administración',
              title: 'Panel Reflexcam',
              subtitle: 'Servicios, usuarios y seguimiento de proyectos.',
              trailing: IconButton(
                tooltip: 'Cerrar sesión',
                onPressed: widget.onSignOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ),
            TabBar(
              controller: _tabs,
              isScrollable: true,
              indicatorColor: ReflexColors.orange,
              labelColor: ReflexColors.orangeLight,
              unselectedLabelColor: ReflexColors.muted,
              tabs: tabs,
            ),
            Expanded(
              child: TabBarView(controller: _tabs!, children: views),
            ),
          ],
        );
      },
    );
  }
}

class _BootstrapView extends StatelessWidget {
  const _BootstrapView({
    required this.repository,
    required this.onBootstrapped,
  });

  final AdminRepository repository;
  final VoidCallback onBootstrapped;

  @override
  Widget build(BuildContext context) {
    final uid = repository.currentUserId;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const ScreenHeader(
          eyebrow: 'Acceso administrativo',
          title: 'Activar primer administrador',
          subtitle: 'Este proyecto puede usar la administración básica de Firestore sin activar facturación.',
        ),
        SurfaceCard(
          child: Column(
            children: [
              const Icon(
                Icons.admin_panel_settings_outlined,
                color: ReflexColors.orange,
                size: 38,
              ),
              const SizedBox(height: 12),
              const Text(
                'Por seguridad, el primer administrador se autoriza desde Firebase Console. La app no permite que una cuenta se otorgue privilegios a sí misma.',
                textAlign: TextAlign.center,
                style: TextStyle(color: ReflexColors.muted),
              ),
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '1. En Firebase Console abre Firestore Database > Datos y busca este documento (la app lo crea al registrar o iniciar sesión):',
                  style: TextStyle(color: ReflexColors.text),
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(
                'userProfiles/$uid',
                style: const TextStyle(
                  color: ReflexColors.orangeLight,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: uid.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(ClipboardData(text: uid));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('UID copiado.')),
                          );
                        },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Copiar UID'),
                ),
              ),
              const SizedBox(height: 6),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '2. Cambia role (texto) a super_admin y deja active (booleano) en true. Si no existen, agrega email y displayName.',
                  style: TextStyle(color: ReflexColors.text),
                ),
              ),
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '3. Guarda el documento y vuelve aquí para verificar el acceso. No uses este procedimiento para otras cuentas.',
                  style: TextStyle(color: ReflexColors.text),
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onBootstrapped,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('VOLVER A COMPROBAR ACCESO'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AdminErrorView extends StatelessWidget {
  const AdminErrorView({
    required this.message,
    this.detail,
    this.onRetry,
    super.key,
  });

  final String message;
  final String? detail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: ReflexColors.orange,
              size: 34,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ReflexColors.text,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: ReflexColors.muted, fontSize: 11),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Intentar de nuevo'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
