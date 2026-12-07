import 'package:flutter/material.dart';

import 'screens/booking_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/gallery_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'services/auth_service.dart';
import 'services/booking_repository.dart';
import 'services/calendar_repository.dart';
import 'services/business_repository.dart';
import 'services/client_project_repository.dart';
import 'services/gallery_repository.dart';
import 'services/service_request_repository.dart';
import 'screens/services_screen.dart';
import 'services/admin_repository.dart';
import 'theme.dart';
import 'widgets/reflex_widgets.dart';

class ReflexCamApp extends StatelessWidget {
  const ReflexCamApp({
    this.authService,
    this.bookingRepository,
    this.galleryRepository,
    this.adminRepository,
    this.businessRepository,
    this.clientProjectRepository,
    this.serviceRequestRepository,
    this.calendarRepository,
    this.manualRequestsEnabled = true,
    super.key,
  });

  final AuthService? authService;
  final BookingRepository? bookingRepository;
  final GalleryRepository? galleryRepository;
  final AdminRepository? adminRepository;
  final BusinessRepository? businessRepository;
  final ClientProjectRepository? clientProjectRepository;
  final ServiceRequestRepository? serviceRequestRepository;
  final CalendarRepository? calendarRepository;
  final bool manualRequestsEnabled;

  @override
  Widget build(BuildContext context) {
    final showServicesPreview =
        Uri.base.queryParameters['screen'] == 'services';
    final resolvedAuthService = authService ?? FirebaseAuthService();
    const calendarUrl = String.fromEnvironment('CALENDAR_SERVICE_URL');
    final calendar =
        calendarRepository ??
        (calendarUrl.isEmpty
            ? null
            : FirebaseCalendarRepository(baseUri: Uri.parse(calendarUrl)));
    if (!manualRequestsEnabled && calendar != null) {
      throw StateError(
        'La integración de calendario requiere solicitudes manuales.',
      );
    }

    return MaterialApp(
      title: 'ReflexCam Studio',
      debugShowCheckedModeBanner: false,
      theme: ReflexTheme.dark,
      home: ReflexCamRoot(
        initialTab: showServicesPreview ? 1 : 0,
        previewSignedIn: showServicesPreview,
        authService: resolvedAuthService,
        bookingRepository: bookingRepository ?? FirebaseBookingRepository(),
        galleryRepository: galleryRepository ?? FirebaseGalleryRepository(),
        adminRepository: adminRepository ?? FirebaseAdminRepository(),
        businessRepository: businessRepository ?? FirebaseBusinessRepository(),
        clientProjectRepository:
            clientProjectRepository ?? FirebaseClientProjectRepository(),
        serviceRequestRepository: manualRequestsEnabled
            ? serviceRequestRepository ??
                  FirebaseServiceRequestRepository(calendarRepository: calendar)
            : null,
        calendarRepository: calendar,
      ),
    );
  }
}

class ReflexCamRoot extends StatefulWidget {
  const ReflexCamRoot({
    required this.initialTab,
    required this.previewSignedIn,
    required this.authService,
    required this.bookingRepository,
    required this.galleryRepository,
    required this.adminRepository,
    required this.businessRepository,
    required this.clientProjectRepository,
    required this.serviceRequestRepository,
    required this.calendarRepository,
    super.key,
  });

  final int initialTab;
  final bool previewSignedIn;
  final AuthService authService;
  final BookingRepository bookingRepository;
  final GalleryRepository galleryRepository;
  final AdminRepository adminRepository;
  final BusinessRepository businessRepository;
  final ClientProjectRepository clientProjectRepository;
  final ServiceRequestRepository? serviceRequestRepository;
  final CalendarRepository? calendarRepository;

  @override
  State<ReflexCamRoot> createState() => _ReflexCamRootState();
}

class _ReflexCamRootState extends State<ReflexCamRoot> {
  late int _selectedTab = widget.initialTab;
  String? _identityUid;
  Stream<BusinessIdentity>? _identityStream;
  Stream<List<ClientProjectSummary>>? _projectStream;
  String? _projectBusinessId;
  String? _businessId;
  Stream<Business?>? _businessStream;
  String? _lastRole;
  bool? _lastActive;

  void _prepareStreams(String uid) {
    if (_identityUid == uid) return;
    _identityUid = uid;
    _identityStream = widget.businessRepository.watchIdentity(uid);
    _projectStream = Stream.value(const []);
    _projectBusinessId = null;
    _businessId = null;
    _businessStream = null;
    _lastRole = null;
    _lastActive = null;
  }

  Future<void> _signOut() async {
    try {
      await widget.authService.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('No se pudo cerrar la sesión: $error')),
        );
    }
  }

  void _openBooking() {
    _selectTab(2);
  }

  void _selectTab(int index) {
    if (_selectedTab == index) return;
    setState(() {
      _selectedTab = index;
      final businessId = _projectBusinessId;
      if (businessId != null && businessId.isNotEmpty && index == 0) {
        _projectStream = widget.clientProjectRepository.watchProjects(
          businessId,
        );
      }
      if (index == 0 || index == 4) {
        _businessId = null;
        _businessStream = null;
        _lastRole = null;
        _lastActive = null;
      }
    });
  }

  void _retryClientData() {
    final uid = _identityUid;
    if (uid == null) return;
    setState(() {
      _identityStream = widget.businessRepository.watchIdentity(uid);
      _projectBusinessId = null;
      _businessId = null;
      _businessStream = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthUser?>(
      stream: widget.previewSignedIn
          ? null
          : widget.authService.authStateChanges,
      initialData: widget.previewSignedIn
          ? const AuthUser(uid: 'preview')
          : widget.authService.currentUser,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudo comprobar la sesión: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) {
          _selectedTab = widget.initialTab;
          _identityUid = null;
          _identityStream = null;
          _projectStream = null;
          _projectBusinessId = null;
          _businessId = null;
          _businessStream = null;
          return LoginScreen(authService: widget.authService);
        }
        _prepareStreams(user.uid);
        if (widget.previewSignedIn) {
          return _buildClientScaffold(
            user,
            const BusinessIdentity(businessId: '', requestedName: ''),
          );
        }
        return StreamBuilder<BusinessIdentity>(
          key: ValueKey('identity-${user.uid}'),
          stream: _identityStream,
          builder: (context, identitySnapshot) {
            if (identitySnapshot.hasError) {
              return Scaffold(
                body: SafeArea(
                  child: _clientDataError(
                    'No se pudo verificar el perfil de la cuenta.',
                  ),
                ),
              );
            }
            if (!identitySnapshot.hasData) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            final identity = identitySnapshot.data!;
            if (_lastRole != identity.role || _lastActive != identity.active) {
              _lastRole = identity.role;
              _lastActive = identity.active;
              _businessId = null;
              _businessStream = null;
              _projectBusinessId = null;
            }
            if (!identity.exists || !identity.active) {
              return Scaffold(
                body: SafeArea(
                  child: _clientDataError(
                    identity.exists
                        ? 'Esta cuenta está desactivada. Contacta a Reflexcam.'
                        : 'El perfil de esta cuenta no está disponible. Contacta a Reflexcam.',
                  ),
                ),
              );
            }
            if (const {
              'super_admin',
              'admin',
              'service_manager',
              'user_manager',
              'project_manager',
            }.contains(identity.role)) {
              return Scaffold(
                body: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: AdminDashboardScreen(
                        key: ValueKey('admin-${user.uid}-${identity.role}'),
                        repository: widget.adminRepository,
                        serviceRequestRepository:
                            widget.serviceRequestRepository,
                        calendarConnected: widget.calendarRepository != null,
                        onSignOut: _signOut,
                      ),
                    ),
                  ),
                ),
              );
            }
            if (identity.role != 'customer') {
              return Scaffold(
                body: SafeArea(
                  child: _clientDataError(
                    'El rol de esta cuenta no es válido. Contacta a Reflexcam.',
                  ),
                ),
              );
            }
            if (_projectBusinessId != identity.businessId) {
              _projectBusinessId = identity.businessId;
              _projectStream = identity.businessId.isEmpty
                  ? Stream.value(const [])
                  : widget.clientProjectRepository.watchProjects(
                      identity.businessId,
                    );
            }
            return _buildClientScaffold(user, identity);
          },
        );
      },
    );
  }

  Widget _buildClientScaffold(AuthUser user, BusinessIdentity identity) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final contentWidth = screenWidth < 480 ? screenWidth : 480.0;
    return ClientMotionScope(
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bodyWidth = constraints.maxWidth < 480
                  ? constraints.maxWidth
                  : 480.0;
              return Center(
                child: SizedBox(
                  width: bodyWidth,
                  height: constraints.maxHeight,
                  child: _ClientTabTransition(
                    tab: _selectedTab,
                    child: _buildCurrentScreen(user, identity),
                  ),
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: Center(
              child: SizedBox(
                width: contentWidth,
                child: _BottomNavigation(
                  selectedIndex: _selectedTab,
                  onSelected: _selectTab,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentScreen(AuthUser user, BusinessIdentity identity) {
    if (_selectedTab == 0 || _selectedTab == 4) {
      if (identity.businessId.isEmpty) {
        _businessId = null;
        _businessStream = null;
        return _buildBusinessScreen(
          user,
          identity.requestedName.isEmpty ? null : identity.requestedName,
          pending: true,
        );
      }
      if (_businessId != identity.businessId) {
        _businessId = identity.businessId;
        _businessStream = widget.businessRepository.watchBusiness(
          identity.businessId,
        );
      }
      return StreamBuilder<Business?>(
        key: ValueKey(identity.businessId),
        stream: _businessStream,
        builder: (context, businessSnapshot) {
          if (businessSnapshot.hasError) {
            return _clientDataError('No se pudo cargar el negocio asignado.');
          }
          if (businessSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final business = businessSnapshot.data;
          if (business == null) {
            return _clientDataError(
              'El negocio asignado no está disponible. Contacta a Reflexcam.',
            );
          }
          return _buildBusinessScreen(user, business.name, pending: false);
        },
      );
    }
    return switch (_selectedTab) {
      1 => ServicesScreen(
        onBook: _openBooking,
        onBack: () => _selectTab(0),
        repository: widget.adminRepository,
      ),
      2 => BookingScreen(
        key: ValueKey('booking-${identity.businessId}'),
        repository: widget.bookingRepository,
        catalogRepository: widget.adminRepository,
        serviceRequestRepository: widget.serviceRequestRepository,
        calendarRepository: widget.calendarRepository,
        businessId: identity.businessId,
        onComplete: () => _selectTab(0),
      ),
      3 => GalleryScreen(
        key: ValueKey('gallery-${identity.businessId}'),
        repository: widget.galleryRepository,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildBusinessScreen(
    AuthUser user,
    String? businessName, {
    required bool pending,
  }) {
    if (_selectedTab == 0) {
      return HomeScreen(
        key: ValueKey('home-${_projectBusinessId ?? ''}'),
        businessName: businessName,
        businessPending: pending,
        projectStream: _projectStream!,
        onRetryProject: _retryClientData,
        onBook: _openBooking,
        onProject: () => _selectTab(3),
      );
    }

    return ProfileScreen(
      userEmail: user.email ?? '',
      businessName: businessName,
      businessPending: pending,
      onSignOut: _signOut,
    );
  }

  Widget _clientDataError(String message) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        TextButton(
          onPressed: _retryClientData,
          child: const Text('Intentar de nuevo'),
        ),
        TextButton(onPressed: _signOut, child: const Text('Cerrar sesión')),
      ],
    ),
  );
}

class _ClientTabTransition extends StatefulWidget {
  const _ClientTabTransition({required this.tab, required this.child});

  final int tab;
  final Widget child;

  @override
  State<_ClientTabTransition> createState() => _ClientTabTransitionState();
}

class _ClientTabTransitionState extends State<_ClientTabTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ClientMotionScope.enabledOf(context)) {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(_ClientTabTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      if (ClientMotionScope.enabledOf(context)) {
        _controller.forward(from: 0);
      } else {
        _controller.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(begin: 0.9, end: 1).animate(_curve),
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.01),
        end: Offset.zero,
      ).animate(_curve),
      child: widget.child,
    ),
  );
}

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    (icon: Icons.home_outlined, label: 'Inicio'),
    (icon: Icons.camera_alt_outlined, label: 'Servicios'),
    (icon: Icons.calendar_month_outlined, label: 'Agendar'),
    (icon: Icons.photo_library_outlined, label: 'Proyectos'),
    (icon: Icons.person_outline, label: 'Perfil'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      decoration: const BoxDecoration(
        color: ReflexColors.nav,
        border: Border(top: BorderSide(color: ReflexColors.line, width: 0.6)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < _items.length; index++)
            Expanded(
              child: InkWell(
                key: ValueKey('navigation-${_items[index].label}'),
                onTap: () => onSelected(index),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _items[index].icon,
                      size: 20,
                      color: selectedIndex == index
                          ? ReflexColors.orange
                          : ReflexColors.muted,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _items[index].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selectedIndex == index
                            ? ReflexColors.orange
                            : ReflexColors.muted,
                        fontSize: 10,
                        letterSpacing: 0.4,
                        fontWeight: selectedIndex == index
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
