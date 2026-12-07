import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/service_request_repository.dart';
import '../services/admin_repository.dart';
import '../services/business_repository.dart';
import '../theme.dart';
import '../widgets/reflex_widgets.dart';

class ServiceRequestsView extends StatefulWidget {
  const ServiceRequestsView({
    required this.repository,
    required this.isAdmin,
    this.businessId = '',
    this.adminRepository,
    this.calendarConnected = false,
    super.key,
  });

  final ServiceRequestRepository repository;
  final bool isAdmin;
  final String businessId;
  final AdminRepository? adminRepository;
  final bool calendarConnected;

  @override
  State<ServiceRequestsView> createState() => _ServiceRequestsViewState();
}

class _ServiceRequestsViewState extends State<ServiceRequestsView> {
  late Stream<List<ServiceRequest>> _requests;
  Future<List<Business>>? _businesses;

  @override
  void initState() {
    super.initState();
    _resetStream();
  }

  @override
  void didUpdateWidget(covariant ServiceRequestsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.businessId != widget.businessId ||
        oldWidget.repository != widget.repository ||
        oldWidget.isAdmin != widget.isAdmin ||
        oldWidget.adminRepository != widget.adminRepository) {
      _resetStream();
    }
  }

  void _resetStream() {
    _requests = widget.isAdmin
        ? widget.repository.watchAll()
        : widget.businessId.isEmpty
        ? Stream.value([])
        : widget.repository.watchForBusiness(widget.businessId);
    _businesses = widget.isAdmin
        ? widget.adminRepository?.listBusinesses()
        : null;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isAdmin && widget.businessId.isEmpty) {
      return const Center(
        child: Text('Tu negocio debe estar aprobado para enviar solicitudes.'),
      );
    }
    if (_businesses != null) {
      return FutureBuilder<List<Business>>(
        future: _businesses,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No se pudieron cargar los negocios.'),
                  TextButton(
                    onPressed: () => setState(_resetStream),
                    child: const Text('Intentar de nuevo'),
                  ),
                ],
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _buildRequests({
            for (final business in snapshot.data!) business.id: business.name,
          });
        },
      );
    }
    return _buildRequests(const {});
  }

  Widget _buildRequests(Map<String, String> businessNames) {
    return StreamBuilder<List<ServiceRequest>>(
      stream: _requests,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No se pudieron cargar las solicitudes.'),
                TextButton(
                  onPressed: () => setState(_resetStream),
                  child: const Text('Intentar de nuevo'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final requests = snapshot.data!;
        if (requests.isEmpty) {
          return const Center(child: Text('No hay solicitudes todavía.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.all(14),
          itemCount: requests.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final request = requests[index];
            final date = widget.calendarConnected
                ? request.scheduledAt.toUtc().subtract(const Duration(hours: 5))
                : request.scheduledAt;
            final status = switch (request.status) {
              'pending' => 'Pendiente de revisión',
              'quoted' => 'Cotizada',
              'approved' => 'Aprobada',
              'rejected' => 'No aprobada',
              _ => 'Estado desconocido: ${request.status}',
            };
            return SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.serviceTitles.join(', '),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text('Estado: $status'),
                  Text(
                    'Fecha solicitada: ${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
                  ),
                  if (request.address.isNotEmpty)
                    Text('Dirección: ${request.address}'),
                  if (request.latitude != null && request.longitude != null)
                    Text(
                      'Coordenadas: ${request.latitude}, ${request.longitude}',
                    ),
                  if (request.logistics.isNotEmpty)
                    Text('Detalles: ${request.logistics}'),
                  if (request.extraIds.isNotEmpty)
                    Text(
                      'Adicionales: ${request.extraIds.map(_extraTitle).join(', ')}',
                    ),
                  if (request.quoteAmount != null)
                    Text('Cotización: \$${request.quoteAmount} COP'),
                  if (request.adminNote.isNotEmpty)
                    Text('Respuesta: ${request.adminNote}'),
                  if (widget.isAdmin) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Negocio: ${businessNames[request.businessId] ?? request.businessId} · Cliente: ${request.userId}',
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'IDs de servicios: ${request.serviceIds.join(', ')}',
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 11,
                      ),
                    ),
                    const Text(
                      'Verifica los servicios antes de cotizar.',
                      style: TextStyle(color: ReflexColors.muted, fontSize: 11),
                    ),
                    TextButton(
                      onPressed:
                          widget.calendarConnected &&
                              request.status == 'approved'
                          ? null
                          : () async {
                              final saved = await showDialog<bool>(
                                context: context,
                                builder: (_) => _RespondDialog(
                                  repository: widget.repository,
                                  request: request,
                                ),
                              );
                              if (!context.mounted || saved != true) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Respuesta guardada.'),
                                ),
                              );
                            },
                      child: const Text('REVISAR SOLICITUD'),
                    ),
                    if (widget.calendarConnected &&
                        request.status == 'approved')
                      const Text(
                        'La solicitud aprobada no se puede modificar desde la app.',
                        style: TextStyle(
                          color: ReflexColors.muted,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

String _extraTitle(String id) => switch (id) {
  'styling_assistant' => 'Asistente de estilismo',
  'extra_lighting' => 'Iluminación extra',
  'express_delivery' => 'Entrega express',
  _ => id,
};

class _RespondDialog extends StatefulWidget {
  const _RespondDialog({required this.repository, required this.request});

  final ServiceRequestRepository repository;
  final ServiceRequest request;

  @override
  State<_RespondDialog> createState() => _RespondDialogState();
}

class _RespondDialogState extends State<_RespondDialog> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.request.quoteAmount?.toString() ?? '',
  );
  late final _note = TextEditingController(text: widget.request.adminNote);
  late String _status = widget.request.status == 'pending'
      ? 'quoted'
      : widget.request.status;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.updateResponse(
        widget.request.id,
        status: _status,
        quoteAmount: _status == 'rejected' ? null : int.parse(_amount.text),
        note: _note.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = 'No se pudo guardar: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Revisar solicitud'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem(value: 'quoted', child: Text('Cotizada')),
                DropdownMenuItem(value: 'approved', child: Text('Aprobada')),
                DropdownMenuItem(value: 'rejected', child: Text('No aprobada')),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _status = value!),
            ),
            if (_status != 'rejected')
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Cotización total en COP',
                ),
                validator: (value) {
                  final amount = int.tryParse(value ?? '');
                  return amount == null || amount <= 0 || amount > 1000000000
                      ? 'Ingresa un valor válido.'
                      : null;
                },
              ),
            TextFormField(
              controller: _note,
              maxLength: 2000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Observación para el cliente',
              ),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Guardando...' : 'Guardar'),
      ),
    ],
  );
}
