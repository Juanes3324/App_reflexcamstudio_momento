import 'package:flutter/material.dart';

import '../../services/admin_repository.dart';
import '../../services/business_repository.dart';
import '../../theme.dart';
import '../../widgets/reflex_widgets.dart';
import 'admin_dashboard_screen.dart';

class AdminBusinessesView extends StatefulWidget {
  const AdminBusinessesView({required this.repository, super.key});

  final AdminRepository repository;

  @override
  State<AdminBusinessesView> createState() => _AdminBusinessesViewState();
}

class _AdminBusinessesViewState extends State<AdminBusinessesView> {
  late Future<List<Business>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.listBusinesses();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = widget.repository.listBusinesses();
    });
  }

  Future<void> _edit([Business? business]) async {
    final result = await showDialog<_BusinessFormResult>(
      context: context,
      builder: (_) => _BusinessDialog(business: business),
    );
    if (result == null || !mounted) return;
    try {
      await widget.repository.saveBusiness(
        id: business?.id,
        name: result.name,
        contactEmail: result.email,
        active: result.active,
      );
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Negocio guardado.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo guardar el negocio: ${error is StateError
                ? error.message
                : error is ArgumentError
                ? error.message
                : error}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: SizedBox(
            width: double.infinity,
            child: PrimaryButton(
              label: 'NUEVO NEGOCIO',
              onPressed: _edit,
              height: 44,
              icon: Icons.add_business_outlined,
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Business>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(color: ReflexColors.orange),
                );
              }
              if (snapshot.hasError) {
                return AdminErrorView(
                  message: 'No se pudieron cargar los negocios.',
                  onRetry: _reload,
                );
              }
              final businesses = snapshot.data ?? const <Business>[];
              if (businesses.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aún no hay negocios. Crea el primero y asígnale usuarios desde la pestaña Usuarios.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ReflexColors.muted),
                    ),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  itemCount: businesses.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final business = businesses[index];
                    return SurfaceCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.storefront_outlined,
                            color: ReflexColors.orange,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  business.name,
                                  style: const TextStyle(
                                    color: ReflexColors.text,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  [
                                    if (business.contactEmail.isNotEmpty)
                                      business.contactEmail,
                                    business.active ? 'Activo' : 'Inactivo',
                                  ].join(' · '),
                                  style: const TextStyle(
                                    color: ReflexColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Editar negocio',
                            onPressed: () => _edit(business),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BusinessFormResult {
  const _BusinessFormResult(this.name, this.email, this.active);

  final String name;
  final String email;
  final bool active;
}

class _BusinessDialog extends StatefulWidget {
  const _BusinessDialog({this.business});

  final Business? business;

  @override
  State<_BusinessDialog> createState() => _BusinessDialogState();
}

class _BusinessDialogState extends State<_BusinessDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late bool _active;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.business?.name ?? '');
    _email = TextEditingController(text: widget.business?.contactEmail ?? '');
    _active = widget.business?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.business == null ? 'Nuevo negocio' : 'Editar negocio'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Nombre del negocio',
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Escribe el nombre del negocio'
                    : null,
              ),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo de contacto (opcional)',
                ),
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) return null;
                  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
                      ? null
                      : 'Correo no válido';
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Negocio activo'),
                value: _active,
                onChanged: (value) => setState(() => _active = value),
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
              Navigator.pop(
                context,
                _BusinessFormResult(_name.text, _email.text, _active),
              );
            }
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
