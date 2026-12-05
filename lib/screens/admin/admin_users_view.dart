import 'package:flutter/material.dart';

import '../../services/admin_repository.dart';
import '../../services/business_repository.dart';
import '../../theme.dart';
import '../../widgets/reflex_widgets.dart';
import 'admin_dashboard_screen.dart';

class AdminUsersView extends StatefulWidget {
  const AdminUsersView({required this.repository, super.key});

  final AdminRepository repository;

  @override
  State<AdminUsersView> createState() => _AdminUsersViewState();
}

class _AdminUsersViewState extends State<AdminUsersView> {
  String _query = '';
  late Future<List<AdminUser>> _future;
  List<Business> _businesses = const [];

  @override
  void initState() {
    super.initState();
    _future = widget.repository.listUsers();
    _loadBusinesses();
  }

  Future<void> _loadBusinesses() async {
    try {
      final businesses = await widget.repository.listBusinesses();
      if (mounted) setState(() => _businesses = businesses);
    } catch (_) {
      // La asignación queda oculta si no se pueden leer los negocios.
    }
  }

  Future<void> _setBusiness(AdminUser user, String businessId) async {
    try {
      await widget.repository.setUserBusiness(user.uid, businessId);
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Negocio asignado.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo asignar el negocio: $error')),
      );
    }
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = widget.repository.listUsers();
    });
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
              hintText: 'Buscar correo o nombre...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<AdminUser>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(color: ReflexColors.orange),
                );
              }
              if (snapshot.hasError) {
                return AdminErrorView(
                  message: 'No se pudieron cargar los usuarios.',
                  detail: snapshot.error.toString(),
                  onRetry: _reload,
                );
              }
              final query = _query.trim().toLowerCase();
              final users = (snapshot.data ?? []).where((user) {
                return query.isEmpty ||
                    user.email.toLowerCase().contains(query) ||
                    user.displayName.toLowerCase().contains(query) ||
                    user.requestedBusinessName.toLowerCase().contains(query) ||
                    user.uid.toLowerCase().contains(query);
              }).toList();
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  children: [
                    if (users.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Text(
                          'No hay usuarios que coincidan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: ReflexColors.muted),
                        ),
                      )
                    else
                      for (final user in users) ...[
                        SurfaceCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.displayName.isEmpty
                                    ? user.email.isEmpty
                                          ? user.uid
                                          : user.email
                                    : user.displayName,
                                style: const TextStyle(
                                  color: ReflexColors.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (user.role == 'customer' &&
                                  user.requestedBusinessName.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Negocio indicado: ${user.requestedBusinessName}',
                                  style: const TextStyle(
                                    color: ReflexColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              if (user.email.isNotEmpty ||
                                  user.isCurrentUser) ...[
                                const SizedBox(height: 3),
                                Text(
                                  user.isCurrentUser
                                      ? '${user.email.isEmpty ? user.uid : user.email} · Tu cuenta'
                                      : user.email,
                                  style: const TextStyle(
                                    color: ReflexColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 9),
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _validRole(user.role),
                                      decoration: const InputDecoration(
                                        labelText: 'Rol',
                                        isDense: true,
                                      ),
                                      items: const [
                                        DropdownMenuItem(
                                          value: 'customer',
                                          child: Text('Cliente'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'project_manager',
                                          child: Text('Gestor de proyectos'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'service_manager',
                                          child: Text('Gestor de servicios'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'user_manager',
                                          child: Text('Gestor de usuarios'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'admin',
                                          child: Text('Administrador'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'super_admin',
                                          child: Text('Superadministrador'),
                                        ),
                                      ],
                                      onChanged: user.isCurrentUser
                                          ? null
                                          : (role) {
                                              if (role != null) {
                                                _setRole(user, role);
                                              }
                                            },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: user.active
                                        ? 'Desactivar acceso a Reflexcam'
                                        : 'Activar acceso a Reflexcam',
                                    onPressed: user.isCurrentUser
                                        ? null
                                        : () => _setActive(user, !user.active),
                                    icon: Icon(
                                      user.active
                                          ? Icons.person_outline_rounded
                                          : Icons.person_off_outlined,
                                      color: user.active
                                          ? const Color(0xFFFF8C80)
                                          : ReflexColors.success,
                                    ),
                                  ),
                                ],
                              ),
                              if (user.role == 'customer' &&
                                  !user.isCurrentUser &&
                                  _businesses.isNotEmpty) ...[
                                const SizedBox(height: 9),
                                DropdownButtonFormField<String>(
                                  key: ValueKey(
                                    'business-${user.uid}-${user.businessId}',
                                  ),
                                  initialValue:
                                      _businesses.any(
                                        (business) =>
                                            business.id == user.businessId,
                                      )
                                      ? user.businessId
                                      : '',
                                  decoration: const InputDecoration(
                                    labelText: 'Negocio',
                                    isDense: true,
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: '',
                                      child: Text('Sin negocio asignado'),
                                    ),
                                    for (final business in _businesses)
                                      DropdownMenuItem(
                                        value: business.id,
                                        child: Text(
                                          business.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (businessId) {
                                    if (businessId != null &&
                                        businessId != user.businessId) {
                                      _setBusiness(user, businessId);
                                    }
                                  },
                                ),
                              ],
                            ],
                          ),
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

  String _validRole(String role) {
    const roles = {
      'customer',
      'project_manager',
      'service_manager',
      'user_manager',
      'admin',
      'super_admin',
    };
    return roles.contains(role) ? role : 'customer';
  }

  Future<void> _setRole(AdminUser user, String role) async {
    try {
      await widget.repository.setUserRole(user.uid, role);
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Rol actualizado a $role.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo actualizar el rol: $error')),
      );
    }
  }

  Future<void> _setActive(AdminUser user, bool activate) async {
    try {
      await widget.repository.setUserActive(user.uid, activate);
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cambiar la cuenta: $error')),
      );
    }
  }
}
