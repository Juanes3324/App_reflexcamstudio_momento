import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/booking_repository.dart';
import '../services/admin_repository.dart';
import '../services/calendar_repository.dart';
import '../services/location_search_repository.dart';
import '../services/service_request_repository.dart';
import 'service_requests_view.dart';
import '../theme.dart';
import '../widgets/reflex_widgets.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    required this.onComplete,
    required this.repository,
    this.catalogRepository,
    this.locationSearchRepository,
    this.serviceRequestRepository,
    this.calendarRepository,
    this.businessId = '',
    super.key,
  });

  final VoidCallback onComplete;
  final BookingRepository repository;
  final AdminRepository? catalogRepository;
  final LocationSearchRepository? locationSearchRepository;
  final ServiceRequestRepository? serviceRequestRepository;
  final CalendarRepository? calendarRepository;
  final String businessId;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  int _step = 0;
  late DateTime _displayedMonth;
  late int _selectedDay;
  String _selectedTime = '10:00';
  String _location = 'Estudio Reflexcam';
  LatLng? _selectedLocation;
  bool _termsAccepted = false;
  bool _isSubmitting = false;
  bool _calendarLoading = false;
  String? _calendarError;
  Set<int>? _unavailableDays;
  int _calendarGeneration = 0;
  Timer? _calendarTimer;
  bool _showLocationMap = false;
  bool _searchingLocation = false;
  bool _searchedLocation = false;
  int _locationSearchGeneration = 0;
  int _mapSearchRevision = 0;
  List<LocationSearchResult> _locationResults = const [];
  late final LocationSearchRepository _locationSearch =
      widget.locationSearchRepository ?? PhotonLocationSearchRepository();
  BookingCheckout? _checkout;
  String? _manualRequestId;
  String? _catalogError;
  String? _catalogNotice;
  bool _catalogLoading = false;
  late List<_BookingService> _availableServices;
  StreamSubscription<List<AdminService>>? _catalogSubscription;
  final Set<String> _selectedServices = {};
  final Set<String> _selectedExtras = {};
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _logisticsController = TextEditingController();

  static const _fallbackServices = [
    _BookingService(
      id: 'product_branding',
      category: 'Foto estudio',
      title: 'Fotografía de Producto & Branding',
      description: 'Tomas en alta resolución para ecommerce, catálogo y redes con calibración de color, iluminación estroboscópica y tethering en vivo.',
      deliverable: '30 fotos retocadas',
      price: 350000,
      icon: Icons.camera_alt_outlined,
      tag: '4H ESTUDIO',
    ),
    _BookingService(
      id: 'promotional_video',
      category: 'Video 4K / 60P',
      title: 'Video Promocional & Reels',
      description: 'Producción audiovisual y reels verticales 9:16 cinematográficos, etalonaje profesional y optimización para anuncios de alto impacto.',
      deliverable: '3 formatos editados',
      price: 200000,
      icon: Icons.videocam_outlined,
      tag: 'TOP CHOICE',
    ),
    _BookingService(
      id: 'event_coverage',
      category: 'Multicámara',
      title: 'Cobertura de Evento',
      description: 'Registro documental de congresos, pasarelas y lanzamientos de producto con entrega express para prensa y comunicación digital.',
      deliverable: 'Galería digital rápida',
      price: 250000,
      icon: Icons.bolt_outlined,
      tag: 'EVENTO',
    ),
    _BookingService(
      id: 'fashion_lookbook',
      category: 'Director de arte',
      title: 'Lookbook & Moda Editorial',
      description: 'Dirección de arte completa, modelos, estilismo y scouting de locación enfocado en colecciones de temporada y campañas editoriales.',
      deliverable: 'Full production pack',
      price: 250000,
      icon: Icons.copy_all_outlined,
      tag: 'EDITORIAL',
    ),
  ];

  static const _extras = [
    (
      id: 'styling_assistant',
      title: 'Asistente de estilismo',
      price: 80000,
      description:
          'Apoyo durante la sesión para organizar y ajustar el vestuario y la presentación según el proyecto.',
    ),
    (
      id: 'extra_lighting',
      title: 'Iluminación extra',
      price: 50000,
      description:
          'Iluminación adicional para adaptar la luz de la sesión a las necesidades de la producción.',
    ),
    (
      id: 'express_delivery',
      title: 'Entrega express',
      price: 70000,
      description:
          'Prioridad en la entrega del material. El plazo se acuerda con el estudio según el proyecto.',
    ),
  ];

  static const _monthNames = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  static const _weekdayNames = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  int get _daysInMonth =>
      DateTime(_displayedMonth.year, _displayedMonth.month + 1, 0).day;

  int get _leadingDays =>
      DateTime(_displayedMonth.year, _displayedMonth.month).weekday - 1;

  String get _monthName => _monthNames[_displayedMonth.month - 1];

  String get _selectedWeekday =>
      _weekdayNames[DateTime(
            _displayedMonth.year,
            _displayedMonth.month,
            _selectedDay,
          ).weekday -
          1];

  @override
  void initState() {
    super.initState();
    _availableServices = widget.serviceRequestRepository == null
        ? _fallbackServices
        : [];
    final bookingDate = _todayNow.add(const Duration(days: 1));
    _displayedMonth = DateTime(bookingDate.year, bookingDate.month);
    _selectedDay = bookingDate.day;
    if (widget.calendarRepository != null) {
      _refreshAvailability();
      _calendarTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (_step == 1 && !_isSubmitting) _refreshAvailability();
      });
    }
    if (widget.catalogRepository != null) {
      _catalogLoading = widget.serviceRequestRepository != null;
      _catalogSubscription = widget.catalogRepository!
          .watchActiveServices()
          .listen(
            (services) {
              if (!mounted) return;
              setState(() {
                _catalogError = null;
                _catalogLoading = false;
                if (services.isNotEmpty ||
                    widget.serviceRequestRepository != null) {
                  _availableServices = services
                      .map(
                        (service) => _BookingService(
                          id: service.id,
                          category: service.category,
                          title: service.title,
                          description: service.description,
                          deliverable: service.deliverable,
                          price: service.price,
                          icon: Icons.camera_alt_outlined,
                          tag: service.deliverable,
                        ),
                      )
                      .toList();
                }
                final previousCount = _selectedServices.length;
                _selectedServices.removeWhere(
                  (title) => !_availableServices.any(
                    (service) => service.title == title,
                  ),
                );
                if (_selectedServices.length != previousCount) {
                  _catalogNotice =
                      'El catálogo cambió y se retiró un servicio seleccionado. Revisa tu selección.';
                  if (_selectedServices.isEmpty && _step > 0) _step = 0;
                }
              });
            },
            onError: (Object error) {
              if (!mounted) return;
              setState(() {
                _catalogLoading = false;
                _catalogError = 'No se pudo cargar el catálogo: $error';
                if (widget.serviceRequestRepository != null) {
                  _availableServices = [];
                  if (_step > 0) _step = 0;
                }
              });
            },
          );
    }
  }

  int get _servicesTotal => _availableServices
      .where((service) => _selectedServices.contains(service.title))
      .fold(0, (total, service) => total + service.price);

  int get _extrasTotal => _extras
      .where((extra) => _selectedExtras.contains(extra.title))
      .fold(0, (total, extra) => total + extra.price);

  int get _total => _servicesTotal + _extrasTotal;

  @override
  void dispose() {
    _calendarTimer?.cancel();
    _catalogSubscription?.cancel();
    _addressController.dispose();
    _logisticsController.dispose();
    super.dispose();
  }

  DateTime get _todayNow => widget.calendarRepository == null
      ? DateTime.now()
      : DateTime.now().toUtc().subtract(const Duration(hours: 5));

  Future<bool> _refreshAvailability() async {
    final repository = widget.calendarRepository;
    if (repository == null) return true;
    final generation = ++_calendarGeneration;
    final month = _displayedMonth;
    setState(() {
      _calendarLoading = true;
      _calendarError = null;
      _unavailableDays = null;
    });
    try {
      final days = await repository.unavailableDays(month);
      if (!mounted || generation != _calendarGeneration) return false;
      setState(() => _unavailableDays = days);
      return true;
    } catch (error) {
      if (mounted && generation == _calendarGeneration) {
        setState(
          () => _calendarError =
              'No se pudo consultar la disponibilidad. Intenta de nuevo.',
        );
        debugPrint('Error al consultar el calendario: $error');
      }
      return false;
    } finally {
      if (mounted && generation == _calendarGeneration) {
        setState(() => _calendarLoading = false);
      }
    }
  }

  bool get _dateUnavailable =>
      widget.calendarRepository != null &&
      (_unavailableDays == null || _unavailableDays!.contains(_selectedDay));

  void _addressChanged(String value) {
    setState(() {
      _locationSearchGeneration++;
      _searchingLocation = false;
      _searchedLocation = false;
      _locationResults = const [];
      _selectedLocation = null;
    });
  }

  Future<void> _searchLocation() async {
    final query = _addressController.text.trim();
    if (query.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Escribe al menos 3 caracteres para buscar.'),
        ),
      );
      return;
    }
    if (_searchingLocation) return;
    final generation = ++_locationSearchGeneration;
    setState(() {
      _searchingLocation = true;
      _searchedLocation = false;
      _locationResults = const [];
    });
    try {
      final results = await _locationSearch.search(query);
      if (!mounted || generation != _locationSearchGeneration) return;
      setState(() {
        _locationResults = results;
        _searchedLocation = true;
      });
    } catch (error) {
      if (!mounted || generation != _locationSearchGeneration) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo buscar la ubicación: $error')),
      );
    } finally {
      if (mounted && generation == _locationSearchGeneration) {
        setState(() => _searchingLocation = false);
      }
    }
  }

  void _selectSearchResult(LocationSearchResult result) {
    if (result.label.length > 300) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La dirección es demasiado larga. Escribe una referencia más corta y marca el punto.',
          ),
        ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _locationSearchGeneration++;
      _addressController.text = result.label;
      _selectedLocation = result.location;
      _locationResults = const [];
      _searchedLocation = false;
      _showLocationMap = true;
      _mapSearchRevision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_manualRequestId != null) {
      return _ManualConfirmation(
        onComplete: widget.onComplete,
        onSendAnother: () => setState(() => _manualRequestId = null),
      );
    }
    final checkout = _checkout;
    if (checkout != null) {
      return _ConfirmationScreen(
        booking: checkout,
        repository: widget.repository,
        onComplete: widget.onComplete,
      );
    }

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: PageStorageKey('booking-step-$_step'),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BookingHeader(
                  step: _step,
                  onBack: _step == 0
                      ? widget.onComplete
                      : () => setState(() => _step--),
                  onClose: widget.onComplete,
                ),
                if (widget.serviceRequestRepository != null && _step == 0)
                  TextButton.icon(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => SizedBox(
                        height: MediaQuery.sizeOf(context).height * 0.8,
                        child: Column(
                          children: [
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'Mis solicitudes',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ServiceRequestsView(
                                repository: widget.serviceRequestRepository!,
                                isAdmin: false,
                                businessId: widget.businessId,
                                calendarConnected:
                                    widget.calendarRepository != null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('MIS SOLICITUDES'),
                  ),
                if (_catalogError != null && _step == 0)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _catalogError!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                if (_catalogNotice != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_catalogNotice!),
                  ),
                if (widget.serviceRequestRepository != null &&
                    widget.businessId.isEmpty &&
                    _step == 0)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Tu negocio debe estar aprobado antes de enviar una solicitud.',
                    ),
                  ),
                if (widget.serviceRequestRepository != null &&
                    _step == 0 &&
                    _catalogError == null &&
                    _availableServices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: _catalogLoading
                        ? const Center(child: CircularProgressIndicator())
                        : const Text(
                            'No hay servicios disponibles en este momento.',
                          ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 9, 20, 13),
                  child: _ProgressHeader(currentStep: _step),
                ),
                if (_step == 0)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Selecciona tu servicio',
                          style: TextStyle(
                            color: ReflexColors.text,
                            fontSize: 28,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 7),
                        Text(
                          'Elige el tipo de producción que requiere tu marca o proyecto comercial.',
                          style: TextStyle(
                            color: ReflexColors.muted,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildStepContent(),
                ),
              ],
            ),
          ),
        ),
        _buildActionArea(),
      ],
    );
  }

  Widget _buildStepContent() {
    return switch (_step) {
      0 => _buildServiceSelection(),
      1 => _buildDateSelection(),
      2 => _buildLocationSelection(),
      _ => _buildSummary(),
    };
  }

  Widget _buildServiceSelection() {
    return Column(
      children: [
        for (final service in _availableServices) ...[
          _ServiceOption(
            key: ValueKey('booking-service-${service.id}'),
            service: service,
            selected: _selectedServices.contains(service.title),
            onTap: () => setState(() {
              _catalogNotice = null;
              if (!_selectedServices.add(service.title)) {
                _selectedServices.remove(service.title);
              }
            }),
          ),
          const SizedBox(height: 12),
        ],
        SurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    color: ReflexColors.orange,
                    size: 17,
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Modalidad de Producción',
                      style: TextStyle(
                        color: ReflexColors.text,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Eyebrow('Requerido'),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _LocationChoice(
                      icon: Icons.apartment_outlined,
                      label: 'En Estudio\nReflexcam',
                      selected: _location == 'Estudio Reflexcam',
                      onTap: () =>
                          setState(() => _location = 'Estudio Reflexcam'),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _LocationChoice(
                      icon: Icons.storefront_outlined,
                      label: 'En mi negocio /\nLocación',
                      selected: _location == 'Mi negocio / Locación',
                      onTap: () =>
                          setState(() => _location = 'Mi negocio / Locación'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDateSelection() {
    final dayNames = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SelectedSessionCard(
          title: _availableServices
              .firstWhere(
                (service) => _selectedServices.contains(service.title),
              )
              .title,
          stepLabel: 'SERVICIO SELECCIONADO',
          trailing: '4H ESTUDIO',
        ),
        const SizedBox(height: 13),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    color: ReflexColors.orange,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$_monthName ${_displayedMonth.year}',
                      style: const TextStyle(
                        color: ReflexColors.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isCurrentOrPastMonth
                        ? null
                        : () => _changeMonth(-1),
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: () => _changeMonth(1),
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  for (final day in dayNames)
                    Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: const TextStyle(
                            color: ReflexColors.muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _leadingDays + _daysInMonth,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  childAspectRatio: 1.15,
                ),
                itemBuilder: (context, index) {
                  if (index < _leadingDays) return const SizedBox.shrink();
                  final day = index - _leadingDays + 1;
                  final isPast = _isPastDate(day);
                  final unavailable = _unavailableDays?.contains(day) ?? false;
                  final selected = day == _selectedDay && !unavailable;
                  final disabled =
                      isPast ||
                      unavailable ||
                      (widget.calendarRepository != null &&
                          _unavailableDays == null);
                  return Padding(
                    padding: const EdgeInsets.all(2),
                    child: Material(
                      color: selected && !disabled
                          ? ReflexColors.orange
                          : unavailable
                          ? ReflexColors.line
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: disabled
                            ? null
                            : () => setState(() => _selectedDay = day),
                        borderRadius: BorderRadius.circular(12),
                        child: Center(
                          child: Text(
                            '$day',
                            key: ValueKey('calendar-day-$day'),
                            style: TextStyle(
                              color: selected && !disabled
                                  ? const Color(0xFF17120E)
                                  : disabled
                                  ? ReflexColors.muted.withValues(alpha: 0.4)
                                  : ReflexColors.text,
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.w900
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (widget.calendarRepository != null) ...[
                const SizedBox(height: 8),
                if (_calendarLoading)
                  const Text(
                    'Consultando disponibilidad...',
                    style: TextStyle(color: ReflexColors.muted, fontSize: 11),
                  )
                else if (_calendarError != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _calendarError!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _refreshAvailability,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  )
                else
                  Text(
                    _dateUnavailable
                        ? 'La fecha seleccionada no está disponible. Elige otra.'
                        : 'Los días en gris no están disponibles. La solicitud requiere aprobación.',
                    style: const TextStyle(
                      color: ReflexColors.muted,
                      fontSize: 11,
                    ),
                  ),
              ],
              const Divider(color: ReflexColors.line, height: 21),
              const Row(
                children: [
                  Icon(Icons.circle, size: 8, color: ReflexColors.orange),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Fecha seleccionada',
                      style: TextStyle(color: ReflexColors.muted, fontSize: 10),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'ZONA HORARIA (GMT-5)',
                    style: TextStyle(
                      color: ReflexColors.muted,
                      fontSize: 7,
                      letterSpacing: 0.4,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Horario solicitado',
                style: TextStyle(
                  color: ReflexColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '· $_selectedWeekday $_selectedDay',
              style: const TextStyle(color: ReflexColors.muted, fontSize: 11),
            ),
            const SizedBox(width: 8),
            const Text(
              'SUJETO A CONFIRMACIÓN',
              style: TextStyle(
                color: ReflexColors.muted,
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.15,
          children: [
            for (final time in [
              '08:00',
              '09:00',
              '10:00',
              '14:00',
              '15:00',
              '16:00',
            ])
              _TimeSlot(
                time: time,
                selected: time == _selectedTime,
                disabled: _isPastTime(time),
                onTap: _isPastTime(time)
                    ? null
                    : () => setState(() => _selectedTime = time),
              ),
          ],
        ),
        const SizedBox(height: 14),
        SurfaceCard(
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: ReflexColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      color: ReflexColors.muted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                    children: [
                      TextSpan(
                        text: widget.serviceRequestRepository == null
                            ? 'La fecha y hora son una solicitud; el estudio confirmará disponibilidad después del pago.'
                            : 'La fecha y hora son una solicitud; el estudio confirmará la disponibilidad al aprobarla.',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLocationSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SelectedSessionCard(
          title:
              '${_selectedServices.first} · $_selectedWeekday $_selectedDay $_monthName, $_selectedTime',
          stepLabel: 'FECHA SOLICITADA',
          trailing: '4H ESTUDIO',
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Ubicación de la Sesión',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontSize: 28, height: 1.25),
              ),
            ),
            const TagPill('Logística'),
          ],
        ),
        const SizedBox(height: 5),
        const Text(
          'Elige el espacio ideal para el despliegue del equipo técnico.',
          style: TextStyle(
            color: ReflexColors.muted,
            fontSize: 14,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 14),
        _LocationDetailCard(
          selected: _location == 'Estudio Reflexcam',
          icon: Icons.storefront_outlined,
          title: 'Estudio Reflexcam',
          badge: 'RECOMENDADO',
          subtitle: 'Estudio Central · Calle 93 # 12-40, Piso 3',
          detail: 'Ciclorama blanco, iluminación Profoto y set de producto equipado incluido.',
          onTap: () => setState(() {
            _location = 'Estudio Reflexcam';
            _locationSearchGeneration++;
            _searchingLocation = false;
            _searchedLocation = false;
            _locationResults = const [];
          }),
        ),
        const SizedBox(height: 12),
        _LocationDetailCard(
          selected: _location == 'Mi negocio / Locación',
          icon: Icons.apartment_rounded,
          title: 'En mi negocio o locación externa',
          subtitle: 'Desplazamiento del equipo técnico a tu sede u oficina.',
          detail: 'Incluye montaje portátil de luces y tethering en vivo para clientes en Bogotá D.C.',
          onTap: () => setState(() => _location = 'Mi negocio / Locación'),
        ),
        if (_location == 'Mi negocio / Locación') ...[
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('booking-address'),
            controller: _addressController,
            maxLength: 300,
            onChanged: _addressChanged,
            onSubmitted: (_) => _searchLocation(),
            decoration: const InputDecoration(
              hintText: 'Dirección o referencia del lugar',
              prefixIcon: Icon(Icons.location_on_outlined, size: 19),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('booking-search-location'),
            onPressed: _searchingLocation ? null : _searchLocation,
            icon: _searchingLocation
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.search_rounded),
            label: Text(
              _searchingLocation ? 'Buscando...' : 'Buscar ubicación',
            ),
          ),
          const Text(
            'La búsqueda envía el texto a Photon. Selecciona un resultado y confirma el punto en el mapa.',
            style: TextStyle(color: ReflexColors.muted, fontSize: 11),
          ),
          if (_searchedLocation && _locationResults.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'No encontramos coincidencias. Prueba otro nombre o marca el lugar en el mapa.',
                style: TextStyle(color: ReflexColors.muted, fontSize: 12),
              ),
            ),
          if (_locationResults.isNotEmpty)
            Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  for (var index = 0; index < _locationResults.length; index++)
                    ListTile(
                      key: ValueKey('location-result-$index'),
                      leading: const Icon(Icons.place_outlined),
                      title: Text(_locationResults[index].label),
                      onTap: () => _selectSearchResult(_locationResults[index]),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 13),
          OutlinedButton.icon(
            onPressed: () =>
                setState(() => _showLocationMap = !_showLocationMap),
            icon: const Icon(Icons.map_outlined),
            label: Text(
              _showLocationMap
                  ? 'Ocultar mapa'
                  : 'Marcar en el mapa (opcional)',
            ),
          ),
          if (_showLocationMap)
            _LocationMap(
              key: ValueKey('location-map-$_mapSearchRevision'),
              location: _selectedLocation,
              onLocationChanged: (location) => setState(() {
                _selectedLocation = location;
                _locationSearchGeneration++;
                _searchingLocation = false;
                _searchedLocation = false;
                _locationResults = const [];
              }),
            ),
        ] else ...[
          const SizedBox(height: 13),
          const _StudioMapPreview(),
        ],
        const SizedBox(height: 14),
        SurfaceCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.subject_rounded,
                    color: ReflexColors.orange,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Indicaciones de acceso y logística especial',
                      style: TextStyle(
                        color: ReflexColors.text,
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _logisticsController,
                minLines: 2,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Ej: Traeremos 2 modelos, productos frágiles de cristalería, requerimos zona de parqueadero de carga o refrigerador para bebidas...',
                  hintStyle: const TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                  fillColor: ReflexColors.background,
                  contentPadding: const EdgeInsets.all(13),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: ReflexColors.line),
                  ),
                ),
              ),
              const Divider(color: ReflexColors.line, height: 22),
              const Text(
                'Servicios adicionales',
                style: TextStyle(
                  color: ReflexColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Abre cada opción para conocerla; marca la casilla si deseas agregarla.',
                style: TextStyle(color: ReflexColors.muted, fontSize: 11),
              ),
              for (final extra in _extras)
                ExpansionTile(
                  key: ValueKey('booking-extra-info-${extra.id}'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: Checkbox(
                    key: ValueKey('booking-extra-${extra.id}'),
                    value: _selectedExtras.contains(extra.title),
                    activeColor: ReflexColors.orange,
                    onChanged: (value) => setState(() {
                      if (value ?? false) {
                        _selectedExtras.add(extra.title);
                      } else {
                        _selectedExtras.remove(extra.title);
                      }
                    }),
                  ),
                  title: Text(
                    extra.title,
                    style: const TextStyle(
                      color: ReflexColors.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    '\$${_formatPrice(extra.price)} COP',
                    style: const TextStyle(
                      color: ReflexColors.muted,
                      fontSize: 10,
                    ),
                  ),
                  children: [
                    Text(
                      extra.description,
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummary() {
    final deposit = (_total * 0.5).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Resumen de tu reserva',
            style: TextStyle(
              color: ReflexColors.text,
              fontSize: 28,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
        ),
        SurfaceCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    color: ReflexColors.orange,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(child: Eyebrow('Detalles de la sesión')),
                  TextButton.icon(
                    onPressed: () => setState(() => _step = 0),
                    icon: const Icon(Icons.edit_outlined, size: 14),
                    label: const Text('Editar'),
                    style: TextButton.styleFrom(
                      foregroundColor: ReflexColors.orange,
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
              const Divider(color: ReflexColors.line, height: 18),
              _SummaryRow(
                icon: Icons.camera_alt_outlined,
                label: 'Servicio',
                value: _selectedServices.join(', '),
                detail: '4H ESTUDIO  ·  HASTA 30 FOTOS RAW  ·  COLOR GRADING',
              ),
              const Divider(color: ReflexColors.line, height: 20),
              _SummaryRow(
                icon: Icons.calendar_month_outlined,
                label: 'Fecha y hora',
                value:
                    '$_selectedWeekday $_selectedDay de $_monthName, ${_displayedMonth.year}',
                detail: '$_selectedTime AM (GMT-5) · Duración estimada 4h',
              ),
              const Divider(color: ReflexColors.line, height: 20),
              _SummaryRow(
                icon: Icons.location_on_outlined,
                label: 'Lugar',
                value: _location == 'Estudio Reflexcam'
                    ? 'Estudio Reflexcam'
                    : _addressController.text.isEmpty
                    ? 'Punto marcado en el mapa'
                    : _addressController.text,
                detail: _location == 'Estudio Reflexcam'
                    ? 'Calle 93 # 12-40, Piso 3 · Bogotá, Colombia'
                    : _selectedLocation == null
                    ? 'Dirección indicada por el cliente'
                    : '${_selectedLocation!.latitude.toStringAsFixed(5)}, ${_selectedLocation!.longitude.toStringAsFixed(5)}',
              ),
              if (_selectedExtras.isNotEmpty) ...[
                const Divider(color: ReflexColors.line, height: 20),
                _SummaryRow(
                  icon: Icons.auto_awesome_outlined,
                  label: 'Adicionales',
                  value: _selectedExtras.join(', '),
                ),
              ],
              const SizedBox(height: 11),
              if (_location == 'Estudio Reflexcam')
                const _StudioMapPreview(compact: true)
              else if (_selectedLocation != null)
                _LocationMap(location: _selectedLocation)
              else
                _ExternalLocationSummary(location: _selectedLocation),
            ],
          ),
        ),
        const SizedBox(height: 13),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.payments_outlined,
                    color: ReflexColors.orange,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(child: Eyebrow('Resumen económico')),
                  if (widget.serviceRequestRepository == null)
                    const TagPill('ANTICIPO 50%')
                  else
                    const TagPill('REFERENCIA'),
                ],
              ),
              const Divider(color: ReflexColors.line, height: 20),
              _PriceRow(
                label: widget.serviceRequestRepository == null
                    ? 'Total de producción'
                    : 'Valor de referencia',
                value: _total,
              ),
              if (widget.serviceRequestRepository == null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF35261E),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ANTICIPO REQUERIDO (50%)',
                              style: TextStyle(
                                color: ReflexColors.orangeLight,
                                fontSize: 9,
                                letterSpacing: 0.7,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Para bloquear fecha y hora',
                              style: TextStyle(
                                color: ReflexColors.muted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '\$${_formatPrice(deposit)}',
                        style: const TextStyle(
                          color: ReflexColors.orange,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  'Paga el anticipo con Wompi por PSE, transferencia o tarjeta. El estudio confirmará la disponibilidad de la fecha.',
                  style: TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 10,
                    height: 1.45,
                  ),
                ),
              ] else ...[
                const SizedBox(height: 12),
                const Text(
                  'Reflexcam revisará los servicios y enviará una cotización. No se realizará ningún pago ni se reservará la fecha automáticamente.',
                  style: TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 10,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 13),
        SurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              value: _termsAccepted,
              onChanged: (value) =>
                  setState(() => _termsAccepted = value ?? false),
              activeColor: ReflexColors.orange,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Acepto los términos del servicio y la política de cancelación.',
                style: TextStyle(
                  color: ReflexColors.text,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionArea() {
    final canContinue = switch (_step) {
      0 =>
        (widget.serviceRequestRepository == null ||
                widget.businessId.isNotEmpty) &&
            _availableServices.any(
              (service) => _selectedServices.contains(service.title),
            ),
      2 =>
        _location == 'Estudio Reflexcam' ||
            _addressController.text.trim().isNotEmpty ||
            _selectedLocation != null,
      3 => _termsAccepted,
      1 =>
        !_dateUnavailable &&
            !_isPastDate(_selectedDay) &&
            (widget.calendarRepository == null || !_isPastTime(_selectedTime)),
      _ => true,
    };
    final label = switch (_step) {
      0 => 'CONTINUAR A FECHA',
      1 => 'CONTINUAR',
      2 => 'CONTINUAR A RESUMEN',
      _ =>
        widget.serviceRequestRepository == null
            ? 'PAGAR ANTICIPO (50%)'
            : 'ENVIAR SOLICITUD',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 13),
      decoration: const BoxDecoration(
        color: ReflexColors.background,
        border: Border(top: BorderSide(color: ReflexColors.line, width: 0.6)),
      ),
      child: Column(
        children: [
          PrimaryButton(
            label: _isSubmitting
                ? (widget.serviceRequestRepository == null
                      ? 'CONECTANDO CON WOMPI...'
                      : 'ENVIANDO SOLICITUD...')
                : label,
            onPressed: canContinue && !_isSubmitting ? _advance : null,
          ),
          const SizedBox(height: 6),
          Text(
            switch (_step) {
              0 => 'PASO 1 DE 4 · SERVICIO Y DISPONIBILIDAD',
              1 => 'PASO 2 DE 4 · FECHA Y HORARIO',
              2 => 'PASO 3 DE 4 · LUGAR Y LOGÍSTICA',
              _ =>
                widget.serviceRequestRepository == null
                    ? 'PASO 4 DE 4 · REVISIÓN Y ANTICIPO'
                    : 'PASO 4 DE 4 · REVISIÓN DE SOLICITUD',
            },
            style: const TextStyle(
              color: ReflexColors.muted,
              fontSize: 8,
              letterSpacing: 0.75,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _advance() async {
    if (_step < 3) {
      if (_step == 2 &&
          _location == 'Mi negocio / Locación' &&
          _addressController.text.trim().isEmpty &&
          _selectedLocation == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Indica la dirección o marca el lugar en el mapa.'),
            ),
          );
        return;
      }
      setState(() => _step++);
      if (_step == 1 && widget.calendarRepository != null) {
        _refreshAvailability();
      }
      return;
    }
    if (!_termsAccepted) return;
    await _startCheckout();
  }

  Future<void> _startCheckout() async {
    setState(() => _isSubmitting = true);
    try {
      if (widget.calendarRepository != null) {
        if (!await _refreshAvailability() || _dateUnavailable) {
          throw StateError(
            'La fecha no está disponible o no se pudo verificar. Vuelve al calendario.',
          );
        }
      }
      final date = DateTime(
        _displayedMonth.year,
        _displayedMonth.month,
        _selectedDay,
      );
      final time = _selectedTime.split(':');
      final scheduledAt = widget.calendarRepository == null
          ? DateTime(
              date.year,
              date.month,
              date.day,
              int.parse(time[0]),
              int.parse(time[1]),
            )
          : DateTime.utc(
              date.year,
              date.month,
              date.day,
              int.parse(time[0]) + 5,
              int.parse(time[1]),
            );
      final request = BookingRequest(
        serviceIds: _availableServices
            .where((service) => _selectedServices.contains(service.title))
            .map((service) => service.id)
            .toList(),
        serviceTitles: _availableServices
            .where((service) => _selectedServices.contains(service.title))
            .map((service) => service.title)
            .toList(),
        extraIds: _extras
            .where((extra) => _selectedExtras.contains(extra.title))
            .map((extra) => extra.id)
            .toList(),
        scheduledAt: scheduledAt,
        isExternalLocation: _location == 'Mi negocio / Locación',
        address: _location == 'Estudio Reflexcam'
            ? 'Calle 93 # 12-40, Piso 3, Bogotá, Colombia'
            : _addressController.text.trim(),
        latitude: _location == 'Mi negocio / Locación'
            ? _selectedLocation?.latitude
            : null,
        longitude: _location == 'Mi negocio / Locación'
            ? _selectedLocation?.longitude
            : null,
        logistics: _logisticsController.text.trim(),
      );
      final manualRepository = widget.serviceRequestRepository;
      if (manualRepository != null) {
        final id = await manualRepository.createRequest(
          widget.businessId,
          request,
        );
        if (mounted) setState(() => _manualRequestId = id);
        return;
      }
      final checkout = await widget.repository.createCheckout(request);
      if (!await widget.repository.openCheckout(checkout.checkoutUrl)) {
        throw StateError('No se pudo abrir el portal de pago de Wompi.');
      }
      if (mounted) setState(() => _checkout = checkout);
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        _showBookingError(
          error.message ?? 'El servidor no pudo iniciar el pago.',
        );
      }
    } catch (error) {
      if (mounted) _showBookingError(error.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showBookingError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            widget.serviceRequestRepository == null
                ? 'No se pudo iniciar el pago: $message'
                : 'No se pudo enviar la solicitud: $message',
          ),
        ),
      );
  }

  void _changeMonth(int offset) {
    final nextMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + offset,
    );
    final now = _todayNow;
    if (nextMonth.year < now.year ||
        (nextMonth.year == now.year && nextMonth.month < now.month)) {
      return;
    }
    setState(() {
      _displayedMonth = nextMonth;
      if (_selectedDay > _daysInMonth) _selectedDay = _daysInMonth;
      if (_isPastDate(_selectedDay)) {
        _selectedDay = _todayNow.day;
      }
    });
    if (widget.calendarRepository != null) _refreshAvailability();
  }

  bool get _isCurrentOrPastMonth {
    final now = _todayNow;
    return _displayedMonth.year < now.year ||
        (_displayedMonth.year == now.year &&
            _displayedMonth.month <= now.month);
  }

  bool _isPastDate(int day) {
    final today = _todayNow;
    return DateTime(
      _displayedMonth.year,
      _displayedMonth.month,
      day,
    ).isBefore(DateTime(today.year, today.month, today.day));
  }

  bool _isPastTime(String time) {
    if (_isPastDate(_selectedDay)) return true;
    final now = _todayNow;
    if (_displayedMonth.year != now.year ||
        _displayedMonth.month != now.month ||
        _selectedDay != now.day) {
      return false;
    }
    final parts = time.split(':');
    final slot = DateTime(
      now.year,
      now.month,
      now.day,
      int.parse(parts[0]),
      int.parse(parts[1]),
    );
    final comparableNow = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
    return !slot.isAfter(comparableNow);
  }
}

class _BookingService {
  const _BookingService({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.deliverable,
    required this.price,
    required this.icon,
    required this.tag,
  });

  final String id;
  final String category;
  final String title;
  final String description;
  final String deliverable;
  final int price;
  final IconData icon;
  final String tag;
}

class _BookingHeader extends StatelessWidget {
  const _BookingHeader({
    required this.step,
    required this.onBack,
    required this.onClose,
  });

  final int step;
  final VoidCallback onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 9, 13, 10),
      child: Column(
        children: [
          SizedBox(
            height: 36,
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  label: const Text('Atrás'),
                  style: TextButton.styleFrom(
                    foregroundColor: ReflexColors.text,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                Image.asset(
                  'assets/images/reflexcam_logo.png',
                  key: const ValueKey('booking-logo'),
                  width: 28,
                  height: 28,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 6),
                const Text(
                  'REFLEXCAM',
                  style: TextStyle(
                    color: ReflexColors.text,
                    fontSize: 13,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Cerrar',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 19),
                  style: IconButton.styleFrom(
                    backgroundColor: ReflexColors.surface,
                    foregroundColor: ReflexColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Eyebrow('PASO 0${step + 1} / 04', color: ReflexColors.orange),
          const SizedBox(height: 3),
          const Text(
            'AGENDAR SESIÓN',
            style: TextStyle(
              color: ReflexColors.text,
              fontSize: 23,
              height: 1.2,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
          const Divider(color: ReflexColors.line, height: 15),
        ],
      ),
    );
  }
}

class _SelectedSessionCard extends StatelessWidget {
  const _SelectedSessionCard({
    required this.title,
    required this.stepLabel,
    required this.trailing,
  });

  final String title;
  final String stepLabel;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: ReflexColors.background,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.camera_alt_rounded,
              color: ReflexColors.orange,
              size: 18,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow(stepLabel),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ReflexColors.text,
                    fontSize: 13,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TagPill(trailing),
        ],
      ),
    );
  }
}

class _TimeSlot extends StatelessWidget {
  const _TimeSlot({
    required this.time,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final String time;
  final bool selected;
  final bool disabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? ReflexColors.orange : ReflexColors.surface,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: selected ? ReflexColors.orange : ReflexColors.line,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_rounded,
                  color: Color(0xFF17120E),
                  size: 14,
                ),
                const SizedBox(width: 3),
              ],
              Text(
                time,
                style: TextStyle(
                  color: selected
                      ? const Color(0xFF17120E)
                      : disabled
                      ? ReflexColors.muted.withValues(alpha: 0.35)
                      : ReflexColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationDetailCard extends StatelessWidget {
  const _LocationDetailCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.detail,
    required this.onTap,
    this.badge,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final String detail;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ReflexColors.surface,
      borderRadius: BorderRadius.circular(38),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(38),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(38),
            border: Border.all(
              color: selected ? ReflexColors.orange : ReflexColors.line,
              width: selected ? 1.2 : 0.9,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: const BoxDecoration(
                  color: ReflexColors.surfaceRaised,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: ReflexColors.orange, size: 17),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              color: ReflexColors.text,
                              fontSize: 15,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (selected)
                          const Icon(
                            Icons.check_circle,
                            color: ReflexColors.orange,
                            size: 19,
                          ),
                      ],
                    ),
                    if (badge != null) ...[
                      const SizedBox(height: 5),
                      TagPill(badge!),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                    const Divider(color: ReflexColors.line, height: 17),
                    Text(
                      detail,
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 10,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudioMapPreview extends StatelessWidget {
  const _StudioMapPreview({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: Column(
        children: [
          SizedBox(
            height: compact ? 76 : 137,
            width: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: CustomPaint(painter: _MapPainter())),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: ReflexColors.orange,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x663B1A04),
                        blurRadius: 16,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    color: Color(0xFF17120E),
                    size: 20,
                  ),
                ),
                Positioned(
                  bottom: 11,
                  left: 10,
                  child: TagPill(
                    compact ? 'PISO 3 · REFLEXCAM LAB' : 'ESTUDIO REFLEXCAM',
                  ),
                ),
                if (!compact)
                  const Positioned(
                    top: 10,
                    right: 12,
                    child: TagPill('GPS: 4.6781° N, 74.0534° W'),
                  ),
              ],
            ),
          ),
          if (!compact)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              color: ReflexColors.surface,
              child: const Row(
                children: [
                  Icon(
                    Icons.location_on_rounded,
                    color: ReflexColors.orange,
                    size: 17,
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Bogotá, Parque de la 93 (Zona Norte)',
                      style: TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ),
                  Text(
                    'VER EN GOOGLE MAPS ↗',
                    style: TextStyle(
                      color: ReflexColors.orange,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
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

class _LocationMap extends StatefulWidget {
  const _LocationMap({
    required this.location,
    this.onLocationChanged,
    super.key,
  });

  final LatLng? location;
  final ValueChanged<LatLng>? onLocationChanged;

  @override
  State<_LocationMap> createState() => _LocationMapState();
}

class _LocationMapState extends State<_LocationMap> {
  final _controller = MapController();
  bool _usingLocation = false;
  bool _tileError = false;
  int _tileVersion = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _usingLocation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('Activa los servicios de ubicación del dispositivo.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw StateError(
          'Se necesita permiso de ubicación para usar esta opción.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        throw StateError(
          'El permiso está bloqueado. Habilítalo en la configuración de la aplicación.',
        );
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      final location = LatLng(position.latitude, position.longitude);
      widget.onLocationChanged?.call(location);
      _controller.move(location, 16);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _usingLocation = false);
    }
  }

  Future<void> _openAttribution() async {
    try {
      final opened = await launchUrl(
        Uri.https('www.openstreetmap.org', '/copyright'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw StateError('No se pudo abrir la información del mapa.');
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir la información del mapa: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final editable = widget.onLocationChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: editable ? 230 : 170,
            child: Stack(
              children: [
                FlutterMap(
                  key: ValueKey(
                    editable ? 'booking-map' : 'booking-map-preview',
                  ),
                  mapController: _controller,
                  options: MapOptions(
                    initialCenter: location ?? const LatLng(4.711, -74.0721),
                    initialZoom: location == null ? 11 : 16,
                    maxZoom: 19,
                    interactionOptions: InteractionOptions(
                      flags: editable
                          ? InteractiveFlag.all
                          : InteractiveFlag.none,
                    ),
                    onTap: editable
                        ? (_, point) => widget.onLocationChanged!(point)
                        : null,
                  ),
                  children: [
                    TileLayer(
                      key: ValueKey(_tileVersion),
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.reflexcamstudio.app',
                      evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
                      errorTileCallback: (_, _, _) {
                        if (mounted && !_tileError) {
                          setState(() => _tileError = true);
                        }
                      },
                    ),
                    if (location != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: location,
                            width: 40,
                            height: 40,
                            alignment: Alignment.topCenter,
                            child: const Icon(
                              Icons.location_pin,
                              color: ReflexColors.orange,
                              size: 40,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Material(
                    color: Colors.white,
                    child: InkWell(
                      onTap: _openAttribution,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: TextStyle(color: Colors.black, fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                if (editable)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: FilledButton.icon(
                      key: const ValueKey('booking-current-location'),
                      onPressed: _usingLocation ? null : _useCurrentLocation,
                      icon: const Icon(Icons.my_location_rounded, size: 16),
                      label: Text(
                        _usingLocation ? 'Buscando...' : 'Usar mi ubicación',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: ReflexColors.surface,
                        foregroundColor: ReflexColors.text,
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (editable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              location == null
                  ? 'Toca el mapa para marcar el lugar del trabajo.'
                  : 'Ubicación: ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
              style: const TextStyle(color: ReflexColors.muted, fontSize: 11),
            ),
          ),
        if (_tileError)
          Row(
            children: [
              const Expanded(
                child: Text(
                  'No se pudo cargar parte del mapa. Revisa tu conexión.',
                  style: TextStyle(color: ReflexColors.muted, fontSize: 11),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _tileError = false;
                  _tileVersion++;
                }),
                child: const Text('Reintentar'),
              ),
            ],
          ),
      ],
    );
  }
}

class _ExternalLocationSummary extends StatelessWidget {
  const _ExternalLocationSummary({required this.location});

  final LatLng? location;

  @override
  Widget build(BuildContext context) {
    final selectedLocation = location;
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const Icon(
            Icons.push_pin_outlined,
            color: ReflexColors.orange,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              selectedLocation == null
                  ? 'Se utilizará la dirección indicada.'
                  : 'Punto marcado: ${selectedLocation.latitude.toStringAsFixed(5)}, ${selectedLocation.longitude.toStringAsFixed(5)}',
              style: const TextStyle(
                color: ReflexColors.text,
                fontSize: 10,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF171A1D),
    );
    final roadPaint = Paint()
      ..color = const Color(0xFF292C30)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    final thinRoadPaint = Paint()
      ..color = const Color(0xFF202327)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final y in [0.2, 0.52, 0.82]) {
      canvas.drawLine(
        Offset(0, size.height * y),
        Offset(size.width, size.height * (y - 0.03)),
        roadPaint,
      );
    }
    for (final x in [0.18, 0.68, 0.9]) {
      canvas.drawLine(
        Offset(size.width * x, 0),
        Offset(size.width * (x + 0.08), size.height),
        thinRoadPaint,
      );
    }
    final routePaint = Paint()
      ..color = ReflexColors.orange.withValues(alpha: 0.7)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(size.width * 0.63, 0),
      Offset(size.width * 0.55, size.height),
      routePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) => false;
}

class _ServiceOption extends StatelessWidget {
  const _ServiceOption({
    super.key,
    required this.service,
    required this.selected,
    required this.onTap,
  });

  final _BookingService service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ReflexColors.surface,
      borderRadius: BorderRadius.circular(38),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(38),
        child: Container(
          padding: const EdgeInsets.fromLTRB(15, 15, 14, 14),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF211E1F) : ReflexColors.surface,
            borderRadius: BorderRadius.circular(38),
            border: Border.all(
              color: selected ? ReflexColors.orange : ReflexColors.line,
              width: selected ? 1.5 : 0.9,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: ReflexColors.orange.withValues(alpha: 0.12),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    margin: const EdgeInsets.only(top: 5),
                    decoration: BoxDecoration(
                      color: ReflexColors.background,
                      shape: BoxShape.circle,
                      border: Border.all(color: ReflexColors.line),
                    ),
                    child: Icon(
                      service.icon,
                      color: selected ? ReflexColors.orange : ReflexColors.text,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: [
                            TagPill(service.tag),
                            if (_BookingScreenState
                                    ._fallbackServices
                                    .isNotEmpty &&
                                service ==
                                    _BookingScreenState._fallbackServices.first)
                              const TagPill('TOP CHOICE'),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Text(
                          service.title,
                          style: const TextStyle(
                            color: ReflexColors.text,
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? ReflexColors.orange : ReflexColors.line,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 11),
              Text(
                service.description,
                style: const TextStyle(
                  color: ReflexColors.muted,
                  fontSize: 11,
                  height: 1.55,
                ),
              ),
              const Divider(color: ReflexColors.line, height: 20),
              Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_outlined,
                    color: ReflexColors.orangeLight,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      service.deliverable.toUpperCase(),
                      style: const TextStyle(
                        color: ReflexColors.muted,
                        fontSize: 8,
                        letterSpacing: 0.7,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    'Desde \$${_formatPrice(service.price)}',
                    style: TextStyle(
                      color: selected ? ReflexColors.orange : ReflexColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationChoice extends StatelessWidget {
  const _LocationChoice({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF30231B) : ReflexColors.background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? ReflexColors.orange : ReflexColors.line,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: selected ? ReflexColors.orange : ReflexColors.muted,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected
                        ? ReflexColors.orangeLight
                        : ReflexColors.text,
                    fontSize: 10,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.currentStep});
  final int currentStep;

  static const _labels = ['Servicio', 'Fecha', 'Lugar', 'Resumen'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ReflexColors.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: ReflexColors.line),
      ),
      child: Row(
        children: [
          for (var index = 0; index < _labels.length; index++) ...[
            Column(
              children: [
                Container(
                  width: currentStep == index ? 36 : 31,
                  height: currentStep == index ? 36 : 31,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: currentStep == index
                        ? ReflexColors.orange
                        : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: index <= currentStep
                          ? ReflexColors.orange
                          : ReflexColors.line,
                      width: currentStep == index ? 2 : 1,
                    ),
                    boxShadow: currentStep == index
                        ? [
                            BoxShadow(
                              color: ReflexColors.orange.withValues(alpha: 0.3),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    index < currentStep ? '✓' : '${index + 1}',
                    style: TextStyle(
                      color: currentStep == index
                          ? const Color(0xFF17120E)
                          : ReflexColors.orange,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _labels[index],
                  style: TextStyle(
                    color: index <= currentStep
                        ? ReflexColors.orangeLight
                        : ReflexColors.muted.withValues(alpha: 0.55),
                    fontSize: 9,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (index < _labels.length - 1)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.only(left: 7, right: 7, bottom: 19),
                  color: index < currentStep
                      ? ReflexColors.orange
                      : ReflexColors.line,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
    this.detail,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: ReflexColors.orange, size: 17),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  color: ReflexColors.muted,
                  fontSize: 8,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  color: ReflexColors.text,
                  fontSize: 11,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 5),
                Text(
                  detail!,
                  style: const TextStyle(
                    color: ReflexColors.muted,
                    fontSize: 8,
                    height: 1.5,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: ReflexColors.muted, fontSize: 11),
          ),
        ),
        Text(
          '\$${_formatPrice(value)}',
          style: const TextStyle(
            color: ReflexColors.text,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _ManualConfirmation extends StatelessWidget {
  const _ManualConfirmation({
    required this.onComplete,
    required this.onSendAnother,
  });

  final VoidCallback onComplete;
  final VoidCallback onSendAnother;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.check_circle_outline,
            color: ReflexColors.orange,
            size: 60,
          ),
          const SizedBox(height: 20),
          Text(
            'Solicitud enviada',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          const Text(
            'Reflexcam revisará tu solicitud y publicará una respuesta en Mis solicitudes. La fecha y el pago aún no están confirmados.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 22),
          PrimaryButton(label: 'VOLVER AL INICIO', onPressed: onComplete),
          const SizedBox(height: 10),
          TextButton(
            key: const Key('send-another-request'),
            onPressed: onSendAnother,
            child: const Text('ENVIAR OTRA SOLICITUD'),
          ),
        ],
      ),
    ),
  );
}

class _ConfirmationScreen extends StatelessWidget {
  const _ConfirmationScreen({
    required this.booking,
    required this.repository,
    required this.onComplete,
  });

  final BookingCheckout booking;
  final BookingRepository repository;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: const Color(0xFF23352A),
                borderRadius: BorderRadius.circular(27),
              ),
              child: const Icon(
                Icons.payments_outlined,
                color: ReflexColors.orange,
                size: 43,
              ),
            ),
            const SizedBox(height: 22),
            const Eyebrow('Pago de anticipo'),
            const SizedBox(height: 9),
            Text(
              'Tu reserva\nestá en proceso.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 28, height: 1.12),
            ),
            const SizedBox(height: 12),
            Text(
              'Referencia ${booking.reference} · Anticipo \$${_formatPrice(booking.depositAmount)} COP',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ReflexColors.muted,
                height: 1.5,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 28),
            SurfaceCard(
              child: StreamBuilder<String>(
                stream: repository.watchPaymentStatus(booking.bookingId),
                builder: (context, snapshot) {
                  final status = snapshot.data;
                  final message = snapshot.hasError
                      ? 'No se pudo consultar el estado ahora. Inténtalo más tarde.'
                      : switch (status) {
                          'approved' => 'Pago aprobado. El estudio confirmará la disponibilidad de la fecha solicitada.',
                          'failed' => 'Wompi no aprobó el pago. Contacta al estudio para continuar.',
                          null => 'Esperando confirmación segura de Wompi...',
                          _ => 'Pago pendiente. El estado se actualizará cuando Wompi confirme la transacción.',
                        };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            status == 'approved'
                                ? Icons.check_circle_outline_rounded
                                : status == 'failed'
                                ? Icons.error_outline_rounded
                                : Icons.sync_rounded,
                            color: status == 'approved'
                                ? Colors.green
                                : ReflexColors.orange,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              message,
                              style: const TextStyle(
                                color: ReflexColors.text,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (status == 'pending' && !snapshot.hasError) ...[
                        const SizedBox(height: 12),
                        PrimaryButton(
                          label: 'ABRIR WOMPI',
                          onPressed: () async {
                            try {
                              if (!await repository.openCheckout(
                                booking.checkoutUrl,
                              )) {
                                throw StateError(
                                  'No se pudo abrir el portal de Wompi.',
                                );
                              }
                            } catch (error) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(content: Text(error.toString())),
                                );
                            }
                          },
                          icon: Icons.open_in_new_rounded,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 22),
            PrimaryButton(
              label: 'VOLVER AL INICIO',
              onPressed: onComplete,
              icon: Icons.home_outlined,
            ),
          ],
        ),
      ),
    );
  }
}

String _formatPrice(int price) {
  final digits = price.toString();
  final formatted = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) formatted.write('.');
    formatted.write(digits[index]);
  }
  return formatted.toString();
}
