import 'package:flutter/material.dart';

import '../../services/admin_repository.dart';
import '../../theme.dart';
import '../../widgets/reflex_widgets.dart';
import 'admin_dashboard_screen.dart';

class AdminServicesView extends StatefulWidget {
  const AdminServicesView({required this.repository, super.key});

  final AdminRepository repository;

  @override
  State<AdminServicesView> createState() => _AdminServicesViewState();
}

class _AdminServicesViewState extends State<AdminServicesView> {
  String _query = '';
  late Future<List<AdminService>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.listServices();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = widget.repository.listServices();
    });
  }

  Future<void> _seed() async {
    try {
      await widget.repository.seedExistingCatalog();
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catálogo existente cargado.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cargar el catálogo: $error')),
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
              hintText: 'Buscar servicio...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<AdminService>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(color: ReflexColors.orange),
                );
              }
              if (snapshot.hasError) {
                return AdminErrorView(
                  message: 'No se pudieron cargar los servicios.',
                  detail: snapshot.error.toString(),
                  onRetry: _reload,
                );
              }
              final query = _query.trim().toLowerCase();
              final services = (snapshot.data ?? []).where((service) {
                return query.isEmpty ||
                    service.title.toLowerCase().contains(query) ||
                    service.category.toLowerCase().contains(query);
              }).toList();
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(
                            label: 'NUEVO SERVICIO',
                            onPressed: () => _openEditor(null),
                            height: 48,
                            icon: Icons.add_rounded,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton.filled(
                            tooltip: 'Cargar catálogo existente',
                            onPressed: _seed,
                            icon: const Icon(Icons.cloud_download_outlined),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (services.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Text(
                          'No hay servicios disponibles. Crea uno o usa el botón de cargar catálogo existente.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: ReflexColors.muted),
                        ),
                      )
                    else
                      for (final service in services) ...[
                        _ServiceCard(
                          service: service,
                          onEdit: () => _openEditor(service),
                          onToggle: () => _toggle(service),
                          onDelete: () => _delete(service),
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

  Future<void> _toggle(AdminService service) async {
    try {
      await widget.repository.setServiceActive(service.id, !service.active);
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cambiar el estado: $error')),
      );
    }
  }

  Future<void> _delete(AdminService service) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Retirar servicio'),
        content: Text(
          '¿Retirar "${service.title}" del catálogo? Se conservarán sus reservas e historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Retirar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.deleteService(service.id);
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Servicio retirado del catálogo.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo retirar el servicio: $error')),
      );
    }
  }

  Future<void> _openEditor(AdminService? existing) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ReflexColors.surface,
      builder: (_) => _ServiceEditor(
        repository: widget.repository,
        existing: existing,
        onSaved: _reload,
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.service,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final AdminService service;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: service.imageUrl.isEmpty
                ? Container(
                    width: 82,
                    height: 82,
                    color: ReflexColors.surfaceRaised,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.photo_outlined,
                      color: ReflexColors.muted,
                    ),
                  )
                : Image(
                    image: service.coverAsset != null
                        ? AssetImage(service.coverAsset!)
                        : NetworkImage(service.imageUrl),
                    width: 82,
                    height: 82,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 82,
                      height: 82,
                      color: ReflexColors.surfaceRaised,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: ReflexColors.muted,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ReflexColors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  service.category,
                  style: const TextStyle(
                    color: ReflexColors.orangeLight,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '\$${service.price}',
                  style: const TextStyle(
                    color: ReflexColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        service.active ? 'ACTIVO' : 'INACTIVO',
                        style: TextStyle(
                          color: service.active
                              ? ReflexColors.success
                              : ReflexColors.muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: service.active ? 'Desactivar' : 'Activar',
                      onPressed: onToggle,
                      icon: Icon(
                        service.active
                            ? Icons.toggle_on_rounded
                            : Icons.toggle_off_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar',
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Retirar del catálogo',
                      onPressed: onDelete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Color(0xFFFF8C80),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceEditor extends StatefulWidget {
  const _ServiceEditor({
    required this.repository,
    required this.existing,
    required this.onSaved,
  });

  final AdminRepository repository;
  final AdminService? existing;
  final VoidCallback onSaved;

  @override
  State<_ServiceEditor> createState() => _ServiceEditorState();
}

class _ServiceEditorState extends State<_ServiceEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _id;
  late final TextEditingController _title;
  late final TextEditingController _category;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _imageUrl;
  late final TextEditingController _deliverable;
  late bool _active;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final service = widget.existing;
    _id = TextEditingController(text: service?.id ?? '');
    _title = TextEditingController(text: service?.title ?? '');
    _category = TextEditingController(text: service?.category ?? '');
    _description = TextEditingController(text: service?.description ?? '');
    _price = TextEditingController(
      text: service == null ? '' : service.price.toString(),
    );
    _imageUrl = TextEditingController(text: service?.imageUrl ?? '');
    _deliverable = TextEditingController(text: service?.deliverable ?? '');
    _active = service?.active ?? true;
  }

  @override
  void dispose() {
    _id.dispose();
    _title.dispose();
    _category.dispose();
    _description.dispose();
    _price.dispose();
    _imageUrl.dispose();
    _deliverable.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final id = widget.existing == null
          ? (_id.text.trim().isEmpty
                ? _title.text.trim().toLowerCase().replaceAll(
                    RegExp(r'[^a-z0-9]+'),
                    '_',
                  )
                : _id.text.trim())
          : widget.existing!.id;
      await widget.repository.createOrUpdateService(
        AdminService(
          id: id,
          title: _title.text.trim(),
          category: _category.text.trim(),
          description: _description.text.trim(),
          price: int.parse(_price.text.trim()),
          imageUrl: _imageUrl.text.trim(),
          deliverable: _deliverable.text.trim(),
          active: _active,
        ),
        widget.existing != null,
      );
      if (!mounted) return;
      widget.onSaved();
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Servicio guardado correctamente.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: 18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null ? 'Nuevo servicio' : 'Editar servicio',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              if (widget.existing == null)
                TextFormField(
                  controller: _id,
                  decoration: const InputDecoration(
                    labelText: 'ID interno (opcional)',
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return null;
                    return RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(text)
                        ? null
                        : 'Usa letras, números, guiones y guiones bajos.';
                  },
                ),
              if (widget.existing == null) const SizedBox(height: 10),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Título'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'El título es requerido.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _category,
                decoration: const InputDecoration(labelText: 'Categoría'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'La categoría es requerida.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Descripción'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'La descripción es requerida.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Precio COP'),
                validator: (value) {
                  final price = int.tryParse(value?.trim() ?? '');
                  return price == null || price < 0
                      ? 'Ingresa un precio válido.'
                      : null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _imageUrl,
                decoration: const InputDecoration(labelText: 'URL de imagen'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _deliverable,
                decoration: const InputDecoration(
                  labelText: 'Entregable / formato',
                ),
              ),
              SwitchListTile(
                value: _active,
                onChanged: (value) => setState(() => _active = value),
                title: const Text('Servicio activo'),
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 8),
              PrimaryButton(
                label: _saving ? 'GUARDANDO...' : 'GUARDAR SERVICIO',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
