import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:reflexcam_studio/main.dart';
import 'package:reflexcam_studio/reflexcam_app.dart';
import 'package:reflexcam_studio/screens/admin/admin_businesses_view.dart';
import 'package:reflexcam_studio/screens/admin/admin_projects_view.dart';
import 'package:reflexcam_studio/screens/booking_screen.dart';
import 'package:reflexcam_studio/screens/home_screen.dart';
import 'package:reflexcam_studio/screens/login_screen.dart';
import 'package:reflexcam_studio/screens/profile_screen.dart';
import 'package:reflexcam_studio/screens/service_requests_view.dart';
import 'package:reflexcam_studio/screens/services_screen.dart';
import 'package:reflexcam_studio/screens/startup_animation.dart';
import 'package:reflexcam_studio/services/auth_service.dart';
import 'package:reflexcam_studio/services/booking_repository.dart';
import 'package:reflexcam_studio/services/calendar_repository.dart';
import 'package:reflexcam_studio/services/business_repository.dart';
import 'package:reflexcam_studio/services/client_project_repository.dart';
import 'package:reflexcam_studio/services/gallery_repository.dart';
import 'package:reflexcam_studio/services/admin_repository.dart';
import 'package:reflexcam_studio/services/location_search_repository.dart';
import 'package:reflexcam_studio/services/project_timeline.dart';
import 'package:reflexcam_studio/services/service_request_repository.dart';
import 'package:reflexcam_studio/widgets/reflex_widgets.dart';
import 'package:reflexcam_studio/widgets/service_video_preview.dart';

Future<void> _selectBookingService(WidgetTester tester) async {
  final service = find.byKey(
    const ValueKey('booking-service-product_branding'),
  );
  await tester.ensureVisible(service);
  await tester.tap(service);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('booking starts without a service and explains optional extras', (
    tester,
  ) async {
    final bookings = _FakeBookingRepository();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookingScreen(
            onComplete: () {},
            repository: bookings,
            catalogRepository: _FakeAdminRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed,
      isNull,
    );
    await _selectBookingService(tester);
    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed,
      isNotNull,
    );
    await tester.tap(find.text('CONTINUAR A FECHA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR'));
    await tester.pumpAndSettle();

    final extras = [
      (
        id: 'styling_assistant',
        title: 'Asistente de estilismo',
        description: 'Apoyo durante la sesión para organizar y ajustar el vestuario y la presentación según el proyecto.',
      ),
      (
        id: 'extra_lighting',
        title: 'Iluminación extra',
        description: 'Iluminación adicional para adaptar la luz de la sesión a las necesidades de la producción.',
      ),
      (
        id: 'express_delivery',
        title: 'Entrega express',
        description: 'Prioridad en la entrega del material. El plazo se acuerda con el estudio según el proyecto.',
      ),
    ];
    for (final extra in extras) {
      expect(find.text(extra.description), findsNothing);
      await tester.ensureVisible(find.text(extra.title));
      await tester.tap(find.text(extra.title));
      await tester.pumpAndSettle();
      expect(find.text(extra.description), findsOneWidget);
      expect(
        tester
            .widget<Checkbox>(find.byKey(ValueKey('booking-extra-${extra.id}')))
            .value,
        isFalse,
      );
    }

    final express = find.byKey(
      const ValueKey('booking-extra-express_delivery'),
    );
    await tester.ensureVisible(express);
    await tester.tap(express);
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR A RESUMEN'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega express'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile).last);
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAGAR ANTICIPO (50%)'));
    await tester.pumpAndSettle();
    expect(bookings.lastRequest!.extraIds, ['express_delivery']);
  });

  testWidgets(
    'catalog updates do not select services and remove unavailable ones',
    (tester) async {
      final catalog = _BookingCatalogRepository();
      final requests = _FakeServiceRequestRepository();
      addTearDown(catalog.dispose);
      addTearDown(requests.dispose);
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BookingScreen(
              onComplete: () {},
              repository: _FakeBookingRepository(),
              catalogRepository: catalog,
              serviceRequestRepository: requests,
              businessId: 'business',
            ),
          ),
        ),
      );
      final services = await _FakeAdminRepository().watchActiveServices().first;
      catalog.changes.add(services);
      await tester.pumpAndSettle();
      expect(
        tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed,
        isNull,
      );
      await _selectBookingService(tester);
      await tester.tap(find.text('CONTINUAR A FECHA'));
      await tester.pumpAndSettle();
      catalog.changes.add([]);
      await tester.pumpAndSettle();
      expect(find.text('Selecciona tu servicio'), findsOneWidget);
      expect(find.textContaining('El catálogo cambió'), findsOneWidget);
      catalog.changes.add(services);
      await tester.pumpAndSettle();
      expect(
        tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed,
        isNull,
      );
    },
  );

  testWidgets('service covers display bundled images and respect custom URLs', (
    tester,
  ) async {
    final repository = _ServiceImageRepository();
    Future<void> render() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ServicesScreen(
              onBook: () {},
              onBack: () {},
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (id, url, asset) in [
      (
        'product_branding',
        productBrandingDefaultImageUrl,
        'assets/images/product_branding.jpg',
      ),
      (
        'event_coverage',
        eventCoverageDefaultImageUrl,
        'assets/images/event_coverage.jpg',
      ),
      (
        'fashion_lookbook',
        fashionLookbookDefaultImageUrl,
        'assets/images/fashion_lookbook.jpg',
      ),
    ]) {
      repository.serviceId = id;
      repository.imageUrl = url;
      await render();
      final image = tester.widget<PhotoCover>(find.byType(PhotoCover));
      expect(image.assetPath, asset);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName == asset,
        ),
        findsOneWidget,
      );
      repository.imageUrl = 'https://example.com/custom.jpg';
      await render();
      expect(
        tester.widget<PhotoCover>(find.byType(PhotoCover)).assetPath,
        isNull,
      );
    }
  });

  testWidgets('promotional video is shown only for its default cover', (
    tester,
  ) async {
    final repository = _ServiceImageRepository()
      ..serviceId = 'promotional_video'
      ..imageUrl = promotionalVideoDefaultImageUrl;
    Widget screen() => MaterialApp(
      home: Scaffold(
        body: ServicesScreen(
          onBook: () {},
          onBack: () {},
          repository: repository,
        ),
      ),
    );
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byType(ServiceVideoPreview), findsOneWidget);
    repository.imageUrl = 'https://example.com/custom.jpg';
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byType(ServiceVideoPreview), findsNothing);
    expect(find.byType(PhotoCover), findsOneWidget);
  });

  testWidgets('calendar disables unavailable days and fails closed on errors', (
    tester,
  ) async {
    final calendar = _FakeCalendarRepository();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookingScreen(
            onComplete: () {},
            repository: _FakeBookingRepository(),
            calendarRepository: calendar,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectBookingService(tester);
    await tester.tap(find.text('CONTINUAR A FECHA'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await tester.pumpAndSettle();

    final busyDay = find.byKey(const ValueKey('calendar-day-10'));
    final busyTile = find
        .ancestor(of: busyDay, matching: find.byType(InkWell))
        .first;
    expect(tester.widget<InkWell>(busyTile).onTap, isNull);
    final surface = find
        .ancestor(of: busyDay, matching: find.byType(Material))
        .first;
    expect(tester.widget<Material>(surface).color, const Color(0xFF302F33));
    await tester.tap(find.byKey(const ValueKey('calendar-day-11')));
    await tester.pumpAndSettle();
    expect(find.text('Fecha seleccionada'), findsOneWidget);

    calendar.fail = true;
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(
      find.textContaining('No se pudo consultar la disponibilidad'),
      findsOneWidget,
    );
    final button = tester.widget<PrimaryButton>(
      find.byType(PrimaryButton).last,
    );
    expect(button.onPressed, isNull);
    calendar.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('booking rechecks availability before submitting', (
    tester,
  ) async {
    final calendar = _FakeCalendarRepository();
    final bookings = _FakeBookingRepository();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookingScreen(
            onComplete: () {},
            repository: bookings,
            calendarRepository: calendar,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectBookingService(tester);
    await tester.tap(find.text('CONTINUAR A FECHA'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-day-11')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR A RESUMEN'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(CheckboxListTile).last);
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.pumpAndSettle();
    calendar.days.add(11);
    await tester.tap(find.text('PAGAR ANTICIPO (50%)'));
    await tester.pumpAndSettle();
    expect(bookings.lastRequest, isNull);
    expect(find.textContaining('La fecha no está disponible'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('startup skips animation for a restored session', (tester) async {
    final session = Completer<bool>();
    await tester.pumpWidget(
      FirebaseBootstrap(
        initializeSession: () => session.future,
        app: const MaterialApp(home: Text('Aplicación lista')),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(StartupAnimation), findsNothing);
    session.complete(true);
    await tester.pump();
    expect(find.byType(StartupAnimation), findsNothing);
    expect(find.text('Aplicación lista'), findsOneWidget);
  });

  testWidgets('startup shows animation when there is no session', (
    tester,
  ) async {
    final session = Completer<bool>();
    await tester.pumpWidget(
      FirebaseBootstrap(
        initializeSession: () => session.future,
        app: const MaterialApp(home: Text('Aplicación lista')),
      ),
    );
    session.complete(false);
    await tester.pump();
    expect(find.byType(StartupAnimation), findsOneWidget);
    await tester.pump();
    expect(find.text('Aplicación lista'), findsOneWidget);
  });

  testWidgets('startup reports session initialization errors', (tester) async {
    final session = Completer<bool>();
    await tester.pumpWidget(
      FirebaseBootstrap(
        initializeSession: () => session.future,
        app: const MaterialApp(home: Text('Aplicación lista')),
      ),
    );
    session.completeError(StateError('Error de prueba'));
    await tester.pump();
    expect(find.textContaining('No se pudo iniciar Firebase'), findsOneWidget);
    expect(find.textContaining('Error de prueba'), findsOneWidget);
    expect(find.byType(StartupAnimation), findsNothing);
    expect(find.text('Aplicación lista'), findsNothing);
  });

  testWidgets('startup animation respects reduced motion', (tester) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: StartupAnimation(onComplete: () => completed++),
        ),
      ),
    );
    await tester.pump();
    expect(completed, 1);
    await tester.pump(const Duration(seconds: 10));
    expect(completed, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'client motion preserves button actions and respects reduced motion',
    (tester) async {
      var reduceMotion = false;
      late StateSetter update;
      var presses = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduceMotion),
                child: ClientMotionScope(
                  child: Scaffold(
                    body: SurfaceCard(
                      child: Column(
                        children: [
                          const TextField(),
                          PrimaryButton(
                            label: 'Continuar',
                            onPressed: () => presses++,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Datos del cliente');
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Continuar')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        lessThan(1),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(presses, 1);
      update(() => reduceMotion = true);
      await tester.pump();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
      expect(find.text('Datos del cliente'), findsOneWidget);
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(
              find.byType(TweenAnimationBuilder<double>),
            )
            .duration,
        Duration.zero,
      );
      await tester.tap(find.text('Continuar'));
      await tester.pump();
      expect(presses, 2);
    },
  );

  testWidgets('client tab transition shows one active screen', (tester) async {
    final auth = _FakeAuthService();
    addTearDown(auth.dispose);
    await auth.signIn('cliente@example.com', 'password');
    await tester.pumpWidget(_testApp(auth));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Perfil')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hola, Grano de Oro'), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
    final transition = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byType(ProfileScreen),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(transition.opacity.value, lessThan(1));
    await tester.pumpAndSettle();
    expect(transition.opacity.value, 1);
  });

  testWidgets('notification entry points report the service is unavailable', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    addTearDown(auth.dispose);
    await auth.signIn('cliente@example.com', 'password');
    await tester.pumpWidget(_testApp(auth));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notificaciones'));
    await tester.pump();
    expect(
      find.text('Las notificaciones aún no están disponibles.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('navigation-Perfil')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notificaciones'));
    await tester.pump();
    expect(
      find.text('Las notificaciones aún no están disponibles.'),
      findsOneWidget,
    );
  });

  testWidgets('profile opens readable privacy and terms documents', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            onSignOut: () async {},
            userEmail: 'cliente@example.com',
            businessName: 'Mi negocio',
            businessPending: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Privacidad y términos'));
    await tester.pumpAndSettle();

    expect(find.text('Qué información se utiliza'), findsOneWidget);
    expect(find.textContaining('Información general.'), findsOneWidget);
    await tester.tap(find.text('Términos'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitudes y confirmación'), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('terms-document')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancelaciones y cambios'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile support opens WhatsApp and reports launch failures', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var launchResult = true;
    var throwError = false;
    String? launchedUrl;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'launch') {
        throw MissingPluginException('Método no esperado: ${call.method}');
      }
      launchedUrl = call.arguments['url'] as String;
      if (throwError) throw PlatformException(code: 'launch_failed');
      return launchResult;
    });

    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            onSignOut: () async {},
            userEmail: 'cliente@example.com',
            businessName: 'Mi negocio',
            businessPending: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayuda y soporte'));
    await tester.pumpAndSettle();
    expect(launchedUrl, 'https://wa.me/573216621901');
    expect(find.textContaining('No se pudo abrir WhatsApp'), findsNothing);

    launchResult = false;
    await tester.tap(find.text('Ayuda y soporte'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo abrir WhatsApp'), findsOneWidget);

    throwError = true;
    await tester.tap(find.text('Ayuda y soporte'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo abrir WhatsApp'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login contact buttons open WhatsApp and report failures', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final auth = _FakeAuthService();
    addTearDown(auth.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var launchResult = true;
    var launches = 0;
    String? launchedUrl;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'launch') {
        throw MissingPluginException('Método no esperado: ${call.method}');
      }
      launchedUrl = call.arguments['url'] as String;
      launches++;
      return launchResult;
    });

    await tester.pumpWidget(MaterialApp(home: LoginScreen(authService: auth)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(launchedUrl, 'https://wa.me/573216621901');
    expect(launches, 1);

    final contact = find.text('Contactar Concierge Reflexcam');
    await tester.ensureVisible(contact);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(launches, 2);
    expect(launchedUrl, 'https://wa.me/573216621901');

    launchResult = false;
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo abrir WhatsApp'), findsOneWidget);
    expect(find.textContaining('+57 321 662 1901'), findsOneWidget);
  });

  testWidgets(
    'client progress animates updates and reduced motion shows them immediately',
    (tester) async {
      final projects = StreamController<List<ClientProjectSummary>>.broadcast();
      addTearDown(projects.close);
      var reduceMotion = false;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduceMotion),
                child: ClientMotionScope(
                  child: Scaffold(
                    body: HomeScreen(
                      projectStream: projects.stream,
                      onRetryProject: () {},
                      onBook: () {},
                      onProject: () {},
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      projects.add([]);
      await tester.pumpAndSettle();
      ClientProjectSummary project(int points) => ClientProjectSummary(
        title: 'Trabajo',
        currentPhase: 'Producción',
        completedPhases: 0,
        totalPhases: 8,
        progressBasisPoints: points,
      );
      double progress() => tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value!;
      projects.add([project(5000)]);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(progress(), greaterThan(0));
      expect(progress(), lessThan(0.5));
      projects.add([project(7500)]);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(progress(), 0.75);
      update(() => reduceMotion = true);
      await tester.pump();
      projects.add([project(2500)]);
      await tester.pump();
      await tester.pump();
      expect(progress(), 0.25);
      expect(find.text('25%'), findsWidgets);
    },
  );

  testWidgets('home shows real projects and updates their status', (
    tester,
  ) async {
    final projects = StreamController<List<ClientProjectSummary>>.broadcast();
    addTearDown(projects.close);
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeScreen(
            projectStream: projects.stream,
            onRetryProject: () => retries++,
            onBook: () {},
            onProject: () {},
          ),
        ),
      ),
    );
    projects.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Sin proyectos asignados'), findsOneWidget);
    expect(find.text('Aún no tienes proyectos asignados.'), findsOneWidget);
    expect(find.text('Campaña Oro puro'), findsNothing);

    const active = ClientProjectSummary(
      title: 'Sesión en producción',
      currentPhase: 'Producción',
      completedPhases: 1,
      totalPhases: 2,
    );
    const completed = ClientProjectSummary(
      title: 'Entrega realizada',
      currentPhase: 'Proyecto finalizado',
      completedPhases: 2,
      totalPhases: 2,
      status: 'completed',
    );
    projects.add([active, completed]);
    await tester.pumpAndSettle();
    expect(find.text('Sin proyectos asignados'), findsNothing);
    expect(find.text('Aún no tienes proyectos asignados.'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Entrega realizada'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sesión en producción'), findsWidgets);
    expect(find.text('En ejecución'), findsOneWidget);
    expect(find.text('Finalizado'), findsOneWidget);

    projects.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Entrega realizada'), findsNothing);
    expect(find.text('Aún no tienes proyectos asignados.'), findsOneWidget);
    projects.addError(StateError('Sin conexión'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudieron cargar tus proyectos.'), findsOneWidget);
    expect(find.text('Aún no tienes proyectos asignados.'), findsNothing);
    await tester.ensureVisible(find.text('Intentar de nuevo'));
    await tester.tap(find.text('Intentar de nuevo'));
    expect(retries, 1);
  });

  test('project summaries preserve saved status and phase', () {
    final project = clientProjectFromMap({
      'title': 'Entrega',
      'status': 'completed',
      'currentPhaseId': 'done',
      'progressBasisPoints': 10000,
      'phases': [
        {'id': 'done', 'title': 'Proyecto finalizado', 'status': 'completed'},
      ],
    });
    expect(project.status, 'completed');
    expect(project.currentPhase, 'Proyecto finalizado');
    expect(project.progressLabel, '100%');
  });

  testWidgets('phase button shows the live ordered timeline', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final projects = StreamController<List<ClientProjectSummary>>.broadcast();
    addTearDown(projects.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeScreen(
            projectStream: projects.stream,
            onRetryProject: () {},
            onBook: () {},
            onProject: () {},
          ),
        ),
      ),
    );
    projects.add([]);
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('project-phase-button'));
    expect(button, findsNothing);

    ClientProjectSummary summary(String current, {String id = 'a'}) =>
        clientProjectFromMap({
          'title': 'Proyecto',
          'status': current == 'end' ? 'completed' : 'active',
          'currentPhaseId': current,
          'progressBasisPoints': current == 'end' ? 10000 : 5000,
          'phases': [
            {
              'id': 'end',
              'title': 'Entrega',
              'order': 3,
              'status': current == 'end' ? 'completed' : 'pending',
            },
            {
              'id': 'start',
              'title': 'Solicitud',
              'order': 1,
              'status': 'completed',
            },
            {
              'id': 'middle',
              'title': 'Producción',
              'order': 2,
              'status': current == 'end' ? 'completed' : 'in_progress',
            },
          ],
        }, id: id);
    final active = summary('middle');
    expect(active.phases.map((phase) => phase.title), [
      'Solicitud',
      'Producción',
      'Entrega',
    ]);
    projects.add([active]);
    await tester.pumpAndSettle();
    expect(find.text('Fase actual: Producción'), findsWidgets);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Fases del proyecto'), findsOneWidget);
    expect(find.text('Completada'), findsOneWidget);
    expect(find.text('En proceso · Fase actual'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);

    projects.add([summary('end')]);
    await tester.pumpAndSettle();
    expect(find.text('Fase actual: Entrega'), findsWidgets);
    expect(find.text('Completada · Fase actual'), findsOneWidget);
    expect(find.text('100%'), findsWidgets);
    expect(find.text('Fases del proyecto'), findsOneWidget);

    projects.add([summary('middle', id: 'b')]);
    await tester.pumpAndSettle();
    expect(find.text('Fases del proyecto'), findsNothing);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Fases del proyecto'), findsNothing);
  });

  testWidgets('admin creates a zero-progress project and selects a phase', (
    tester,
  ) async {
    final repository = _TimelineAdminRepository();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminProjectsView(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('NUEVO PROYECTO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa el nombre del proyecto'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'Campaña cliente');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(repository.project!.progressBasisPoints, 0);
    expect(repository.project!.phases, hasLength(8));
    expect(find.text('0% · ACTIVE'), findsOneWidget);
    await tester.tap(find.byTooltip('Expandir'));
    await tester.pumpAndSettle();
    final phase = find
        .ancestor(
          of: find.text('Cotización y aprobación'),
          matching: find.byType(Container),
        )
        .first;
    final select = find.descendant(
      of: phase,
      matching: find.text('SELECCIONAR FASE'),
    );
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(repository.project!.currentPhaseId, 'phase_2');
    expect(repository.project!.progressBasisPoints, 1429);
    expect(repository.lastMigration, isFalse);
    expect(find.text('14,29% · ACTIVE'), findsOneWidget);
  });

  testWidgets('legacy timeline is converted only after selecting a phase', (
    tester,
  ) async {
    final repository = _TimelineAdminRepository()
      ..project = const AdminProject(
        id: 'project',
        bookingId: '',
        clientUid: 'client',
        title: 'Trabajo anterior',
        status: 'active',
        currentPhaseId: 'old_1',
        phases: [
          ProjectPhase(
            id: 'old_1',
            title: 'Fase antigua',
            description: '',
            order: 1,
            status: 'in_progress',
          ),
        ],
      );
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminProjectsView(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Expandir'));
    await tester.pumpAndSettle();
    expect(find.text('SELECCIONAR FASE'), findsNothing);
    await tester.tap(find.text('CONVERTIR A 8 FASES'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Convertir'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrega final · 85,71%').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Convertir'));
    await tester.pumpAndSettle();
    expect(repository.lastMigration, isTrue);
    expect(repository.project!.progressBasisPoints, 8571);
    expect(find.text('85,71% · ACTIVE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy project business is assigned only after confirmation', (
    tester,
  ) async {
    final repository = _TimelineAdminRepository()
      ..project = const AdminProject(
        id: 'project',
        bookingId: '',
        clientUid: 'client',
        title: 'Trabajo anterior',
        status: 'active',
        currentPhaseId: 'old_1',
        phases: [],
      )
      ..businesses.add(
        const Business(
          id: 'business-a',
          name: 'Negocio A',
          contactEmail: '',
          active: true,
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminProjectsView(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ASIGNAR NEGOCIO'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirmar'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Negocio A').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(repository.project!.businessId, 'business-a');
    expect(find.text('ASIGNAR NEGOCIO'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('standard phases use exact percentages and ordered statuses', () {
    expect(standardPhaseTitles, hasLength(8));
    expect(standardPhaseBasisPoints.map(formatProgress), [
      '0%',
      '14,29%',
      '28,57%',
      '42,86%',
      '57,14%',
      '71,43%',
      '85,71%',
      '100%',
    ]);
    for (var index = 0; index < 8; index++) {
      expect(standardPhaseIndex(phaseIdAt(index)), index);
      final statuses = standardPhaseStatuses(index);
      for (var phase = 0; phase < 8; phase++) {
        expect(
          statuses[phase],
          phase < index || index == 7
              ? 'completed'
              : phase == index
              ? 'in_progress'
              : 'pending',
        );
      }
    }
    expect(() => standardPhaseStatuses(8), throwsArgumentError);
  });

  test('project progress is calculated from completed phases', () {
    final data = <String, dynamic>{
      'title': 'Campaña',
      'status': 'active',
      'currentPhaseId': 'two',
      'phases': [
        {'id': 'one', 'title': 'Solicitud', 'status': 'completed'},
        {'id': 'two', 'title': 'Producción', 'status': 'in_progress'},
        {'id': 'three', 'title': 'Entrega', 'status': 'pending'},
        {'id': 'four', 'title': 'Final', 'status': 'pending'},
      ],
    };
    final project = clientProjectFromMap(data);
    expect(project.currentPhase, 'Producción');
    expect(project.progress, 0.25);
    data['progressBasisPoints'] = 1429;
    expect(clientProjectFromMap(data).progressLabel, '14,29%');
    expect(clientProjectFromMap(data).progress, 0.1429);
    data.remove('progressBasisPoints');
    data['phases'] = [
      {'id': 'one', 'title': 'Solicitud', 'status': 'in_progress'},
      {'id': 'two', 'title': 'Entrega', 'status': 'pending'},
    ];
    expect(clientProjectFromMap(data).progress, 0);
    data['phases'] = [
      {'id': 'one', 'title': 'Solicitud', 'status': 'completed'},
      {'id': 'two', 'title': 'Entrega', 'status': 'completed'},
    ];
    expect(clientProjectFromMap(data).progress, 1);
    data['phases'] = <Map<String, String>>[];
    expect(clientProjectFromMap(data).progress, 0);
  });

  testWidgets('registration shows pending business and live project progress', (
    tester,
  ) async {
    final businesses = _MutableBusinessRepository();
    final projects = _MutableProjectRepository();
    final auth = _FakeAuthService(
      onCreate: (name) => businesses.setIdentity(
        BusinessIdentity(businessId: '', requestedName: name),
      ),
    );
    addTearDown(auth.dispose);
    addTearDown(businesses.dispose);
    addTearDown(projects.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        auth,
        businessRepository: businesses,
        clientProjectRepository: projects,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-email')),
      'cliente@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'fotografia123',
    );
    await tester.ensureVisible(find.text('CREAR CUENTA'));
    await tester.tap(find.text('CREAR CUENTA'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa el nombre del negocio'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('register-business-name')),
      'El Cafetal',
    );
    await tester.ensureVisible(find.text('CREAR CUENTA'));
    await tester.tap(find.text('CREAR CUENTA'));
    await tester.pumpAndSettle();
    expect(find.text('Hola, El Cafetal'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('navigation-Perfil')));
    await tester.pumpAndSettle();
    expect(find.text('El Cafetal'), findsOneWidget);
    expect(find.text('Pendiente de aprobación'), findsOneWidget);
    expect(find.text('Administración'), findsNothing);
    businesses.setIdentity(
      const BusinessIdentity(
        businessId: 'approved',
        requestedName: 'El Cafetal',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('El Cafetal verificado'), findsOneWidget);
    expect(find.text('Pendiente de aprobación'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('navigation-Inicio')));
    await tester.pumpAndSettle();
    expect(find.text('Hola, El Cafetal verificado'), findsOneWidget);
    expect(projects.lastBusinessId, 'approved');
    projects.setProject(
      const ClientProjectSummary(
        title: 'Sesión de fotos',
        currentPhase: 'Producción',
        completedPhases: 1,
        totalPhases: 4,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sesión de fotos'), findsWidgets);
    expect(find.text('Fase actual: Producción'), findsWidgets);
    expect(find.text('25%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('business form can create, edit and cancel', (tester) async {
    final repository = _FakeAdminRepository();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminBusinessesView(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('NUEVO NEGOCIO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el nombre del negocio'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Grano de Oro');
    await tester.enterText(
      find.byType(TextFormField).last,
      'contacto@example.com',
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(repository.businesses, hasLength(1));
    expect(repository.businesses.single.active, isFalse);
    expect(repository.businesses.single.name, 'Grano de Oro');
    expect(find.text('Grano de Oro'), findsOneWidget);

    await tester.tap(find.byTooltip('Editar negocio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Otro nombre');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repository.businesses.single.name, 'Grano de Oro');

    await tester.tap(find.byTooltip('Editar negocio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'El Cafetal');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repository.businesses.single.name, 'El Cafetal');
  });

  testWidgets('sign in opens the studio and booking can be started', (
    tester,
  ) async {
    final authService = _FakeAuthService();
    addTearDown(authService.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(authService));
    await tester.pumpAndSettle();

    expect(
      tester
          .renderObject<RenderParagraph>(find.text('REFLEXCAM STUDIO'))
          .text
          .style
          ?.fontFamily,
      'Montserrat',
    );
    expect(tester.takeException(), isNull);
    expect(find.text('REFLEXCAM STUDIO'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('login-email')),
      'cliente@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'fotografia123',
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('INGRESAR AL ESTUDIO'));
    await tester.tap(find.text('INGRESAR AL ESTUDIO'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Hola, Grano de Oro'), findsOneWidget);
    final homeLogo = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/images/reflexcam_logo.png',
      ),
    );
    expect(homeLogo, findsOneWidget);
    expect(tester.widget<Image>(homeLogo).fit, BoxFit.contain);
    expect(find.text('Sin proyectos asignados'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('+ AGENDAR SESIÓN'), findsOneWidget);
    expect(find.text('Tus proyectos'), findsOneWidget);
    final homeScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Aún no tienes proyectos asignados.'),
      120,
      scrollable: homeScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Campaña Oro puro'), findsNothing);
    expect(find.text('Aún no tienes proyectos asignados.'), findsOneWidget);
    await tester.drag(homeScrollable, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-portfolio')));
    await tester.pumpAndSettle();
    expect(find.text('Tus proyectos'), findsOneWidget);
    expect(find.text('Campaña Oro puro'), findsOneWidget);
    expect(find.text('Fotografías de producto'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('discipline-Video')));
    await tester.pumpAndSettle();
    expect(find.text('Reels nueva colección'), findsOneWidget);
    expect(find.text('Campaña Oro puro'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('discipline-Todos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('session-Campaña Oro puro')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Esta galería es visible para las cuentas activas de tu negocio y el equipo autorizado de Reflexcam.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('gallery-back-to-sessions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Inicio')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();

    expect(find.text('Selecciona tu servicio'), findsOneWidget);
    final bookingLogo = find.byKey(const ValueKey('booking-logo'));
    expect(bookingLogo, findsOneWidget);
    expect(
      (tester.widget<Image>(bookingLogo).image as AssetImage).assetName,
      'assets/images/reflexcam_logo.png',
    );
    expect(find.text('🦅'), findsNothing);
    expect(find.text('CONTINUAR A FECHA'), findsOneWidget);
    await _selectBookingService(tester);
    await tester.tap(find.text('CONTINUAR A FECHA'));
    await tester.pumpAndSettle();
    expect(bookingLogo, findsOneWidget);
    final bookingDate = DateTime.now().add(const Duration(days: 1));
    final months = [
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
    expect(
      find.text('${months[bookingDate.month - 1]} ${bookingDate.year}'),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    final nextMonth = DateTime(bookingDate.year, bookingDate.month + 1);
    expect(
      find.text('${months[nextMonth.month - 1]} ${nextMonth.year}'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('booking enforces acceptance before submitting', (tester) async {
    final authService = _FakeAuthService();
    final bookingRepository = _FakeBookingRepository();
    addTearDown(authService.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(authService, bookingRepository: bookingRepository),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-email')),
      'cliente@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'fotografia123',
    );
    await tester.ensureVisible(find.text('INGRESAR AL ESTUDIO'));
    await tester.tap(find.text('INGRESAR AL ESTUDIO'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();

    await _selectBookingService(tester);
    for (final label in [
      'CONTINUAR A FECHA',
      'CONTINUAR',
      'CONTINUAR A RESUMEN',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    expect(find.text('Resumen de tu reserva'), findsOneWidget);
    expect(find.text('PAGAR ANTICIPO (50%)'), findsOneWidget);
    await tester.tap(find.text('PAGAR ANTICIPO (50%)'));
    await tester.pumpAndSettle();
    expect(find.text('Resumen de tu reserva'), findsOneWidget);

    final termsCheckbox = find.byType(CheckboxListTile).last;
    await tester.ensureVisible(termsCheckbox);
    await tester.tap(termsCheckbox);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(termsCheckbox).value, isTrue);
    await tester.tap(find.text('PAGAR ANTICIPO (50%)'));
    await tester.pumpAndSettle();

    expect(find.text('PAGO DE ANTICIPO'), findsOneWidget);
    expect(bookingRepository.lastRequest, isNotNull);
    expect(
      bookingRepository.lastRequest!.serviceIds,
      contains('product_branding'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('approved business sends and consults a manual request', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final payments = _FakeBookingRepository();
    final requests = _FakeServiceRequestRepository();
    addTearDown(auth.dispose);
    addTearDown(requests.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await auth.signIn('cliente@example.com', 'password');
    await tester.pumpWidget(
      _testApp(
        auth,
        bookingRepository: payments,
        serviceRequestRepository: requests,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();
    await _selectBookingService(tester);
    for (final label in [
      'CONTINUAR A FECHA',
      'CONTINUAR',
      'CONTINUAR A RESUMEN',
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('ENVIAR SOLICITUD'), findsOneWidget);
    final terms = find.byType(CheckboxListTile).last;
    await tester.ensureVisible(terms);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ENVIAR SOLICITUD'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud enviada'), findsOneWidget);
    expect(requests.lastBusinessId, 'grano-de-oro');
    expect(payments.lastRequest, isNull);
    await tester.tap(find.byKey(const Key('send-another-request')));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud enviada'), findsNothing);
    expect(find.text('ENVIAR SOLICITUD'), findsOneWidget);
    await tester.tap(find.text('ENVIAR SOLICITUD'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud enviada'), findsOneWidget);
    await tester.tap(find.text('VOLVER AL INICIO'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MIS SOLICITUDES'));
    await tester.pumpAndSettle();
    expect(find.text('Estado: Pendiente de revisión'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('business approval is required before requesting a service', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final businesses = _MutableBusinessRepository();
    final requests = _FakeServiceRequestRepository();
    addTearDown(auth.dispose);
    addTearDown(businesses.dispose);
    addTearDown(requests.dispose);
    await auth.signIn('cliente@example.com', 'password');
    await tester.pumpWidget(
      _testApp(
        auth,
        businessRepository: businesses,
        serviceRequestRepository: requests,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Tu negocio debe estar aprobado antes de enviar una solicitud.',
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'CONTINUAR A FECHA'),
          )
          .onPressed,
      isNull,
    );
    expect(requests.lastBusinessId, isNull);
  });

  testWidgets('administrator quotes a manual request', (tester) async {
    final requests = _FakeServiceRequestRepository();
    addTearDown(requests.dispose);
    await requests.createRequest(
      'business',
      BookingRequest(
        serviceIds: const ['photo'],
        serviceTitles: const ['Fotografía'],
        extraIds: const [],
        scheduledAt: DateTime(2026, 12, 1),
        isExternalLocation: false,
        address: 'Estudio',
        logistics: '',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServiceRequestsView(repository: requests, isAdmin: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('REVISAR SOLICITUD'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Cotización total en COP'),
      '250000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Observación para el cliente'),
      'Entrega en una semana',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Estado: Cotizada'), findsOneWidget);
    expect(find.text('Cotización: \$250000 COP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('administration opens and refreshes without framework errors', (
    tester,
  ) async {
    final authService = _FakeAuthService();
    addTearDown(authService.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await authService.signIn('admin@example.com', 'password');
    await tester.pumpWidget(
      _testApp(
        authService,
        adminRepository: _FakeAdminRepository(isAdmin: true),
        businessRepository: _FakeBusinessRepository(role: 'super_admin'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel Reflexcam'), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-Perfil')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Cargar catálogo existente'));
    await tester.pumpAndSettle();
    expect(find.text('Catálogo existente cargado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('INGRESAR AL ESTUDIO'), findsOneWidget);
  });

  testWidgets(
    'role and active changes switch or block the current environment',
    (tester) async {
      final auth = _FakeAuthService();
      final businesses = _MutableBusinessRepository();
      addTearDown(auth.dispose);
      addTearDown(businesses.dispose);
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await auth.signIn('admin@example.com', 'password');
      businesses.setIdentity(
        const BusinessIdentity(
          businessId: '',
          requestedName: '',
          role: 'super_admin',
        ),
      );
      await tester.pumpWidget(
        _testApp(
          auth,
          adminRepository: _FakeAdminRepository(isAdmin: true),
          businessRepository: businesses,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Panel Reflexcam'), findsOneWidget);
      businesses.setIdentity(
        const BusinessIdentity(businessId: '', requestedName: 'Mi negocio'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Panel Reflexcam'), findsNothing);
      expect(find.text('Hola, Mi negocio'), findsOneWidget);
      businesses.setIdentity(
        const BusinessIdentity(
          businessId: '',
          requestedName: '',
          role: 'super_admin',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Panel Reflexcam'), findsOneWidget);
      businesses.setIdentity(
        const BusinessIdentity(businessId: '', requestedName: 'Mi negocio'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hola, Mi negocio'), findsOneWidget);
      businesses.setIdentity(
        const BusinessIdentity(
          businessId: '',
          requestedName: 'Mi negocio',
          active: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Esta cuenta está desactivada. Contacta a Reflexcam.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('navigation-Perfil')), findsNothing);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('INGRESAR AL ESTUDIO'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('external booking accepts a typed address without a map', (
    tester,
  ) async {
    final authService = _FakeAuthService();
    final bookings = _FakeBookingRepository();
    addTearDown(authService.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await authService.signIn('client@example.com', 'password');
    await tester.pumpWidget(_testApp(authService, bookingRepository: bookings));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();
    await _selectBookingService(tester);
    await tester.tap(find.text('CONTINUAR A FECHA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('En mi negocio o locación externa'));
    await tester.tap(find.text('En mi negocio o locación externa'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('booking-address')),
      'Calle 123 # 45-67',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR A RESUMEN'));
    await tester.pumpAndSettle();
    expect(find.text('Calle 123 # 45-67'), findsOneWidget);
    final terms = find.byType(CheckboxListTile).last;
    await tester.ensureVisible(terms);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAGAR ANTICIPO (50%)'));
    await tester.pumpAndSettle();
    expect(bookings.lastRequest!.address, 'Calle 123 # 45-67');
    expect(bookings.lastRequest!.isExternalLocation, isTrue);
    expect(bookings.lastRequest!.latitude, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected map point remains visible in the booking summary', (
    tester,
  ) async {
    final authService = _FakeAuthService();
    final bookings = _FakeBookingRepository();
    addTearDown(authService.dispose);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await authService.signIn('client@example.com', 'password');
    await tester.pumpWidget(_testApp(authService, bookingRepository: bookings));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-Agendar')));
    await tester.pumpAndSettle();
    await _selectBookingService(tester);
    await tester.tap(find.text('CONTINUAR A FECHA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('En mi negocio o locación externa'));
    await tester.tap(find.text('En mi negocio o locación externa'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Marcar en el mapa (opcional)'));
    await tester.tap(find.text('Marcar en el mapa (opcional)'));
    await tester.pumpAndSettle();
    final map = find.byKey(const ValueKey('booking-map'));
    await tester.ensureVisible(map);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(map));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.location_pin), findsOneWidget);
    final selectedPoint = tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;

    await tester.ensureVisible(find.text('Ocultar mapa'));
    await tester.tap(find.text('Ocultar mapa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar en el mapa (opcional)'));
    await tester.pumpAndSettle();
    expect(tester.widget<FlutterMap>(map).options.initialCenter, selectedPoint);

    await tester.ensureVisible(find.text('CONTINUAR A RESUMEN'));
    await tester.tap(find.text('CONTINUAR A RESUMEN'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('booking-map-preview')),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.location_pin), findsOneWidget);
    expect(
      tester
          .widget<FlutterMap>(find.byKey(const ValueKey('booking-map-preview')))
          .options
          .initialCenter,
      selectedPoint,
    );
    expect(find.text('Punto marcado en el mapa'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile).last);
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAGAR ANTICIPO (50%)'));
    await tester.pumpAndSettle();
    expect(bookings.lastRequest!.latitude, selectedPoint.latitude);
    expect(bookings.lastRequest!.longitude, selectedPoint.longitude);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search result centers the map and changing the address clears its pin',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final search = _FakeLocationSearchRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BookingScreen(
              onComplete: () {},
              repository: _FakeBookingRepository(),
              locationSearchRepository: search,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectBookingService(tester);
      await tester.tap(find.text('CONTINUAR A FECHA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CONTINUAR'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('En mi negocio o locación externa'));
      await tester.tap(find.text('En mi negocio o locación externa'));
      await tester.pumpAndSettle();
      final address = find.byKey(const ValueKey('booking-address'));
      await tester.enterText(address, 'Victoria Pereira');
      await tester.ensureVisible(
        find.byKey(const ValueKey('booking-search-location')),
      );
      await tester.tap(find.byKey(const ValueKey('booking-search-location')));
      await tester.pumpAndSettle();
      expect(search.lastQuery, 'Victoria Pereira');
      await tester.ensureVisible(
        find.byKey(const ValueKey('location-result-0')),
      );
      await tester.tap(find.byKey(const ValueKey('location-result-0')));
      await tester.pumpAndSettle();
      final map = find.byKey(const ValueKey('booking-map'));
      await tester.ensureVisible(map);
      expect(
        tester.widget<FlutterMap>(map).options.initialCenter,
        search.result.location,
      );
      expect(find.byIcon(Icons.location_pin), findsOneWidget);

      await tester.ensureVisible(address);
      await tester.enterText(address, 'Otra dirección');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.location_pin), findsNothing);

      final pending = Completer<List<LocationSearchResult>>();
      search.pending = pending;
      await tester.ensureVisible(
        find.byKey(const ValueKey('booking-search-location')),
      );
      await tester.tap(find.byKey(const ValueKey('booking-search-location')));
      await tester.pump();
      await tester.enterText(address, 'Dirección cambiada');
      pending.complete([search.result]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('location-result-0')), findsNothing);
      expect(find.byIcon(Icons.location_pin), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

ReflexCamApp _testApp(
  _FakeAuthService authService, {
  _FakeBookingRepository? bookingRepository,
  _FakeAdminRepository? adminRepository,
  BusinessRepository? businessRepository,
  ClientProjectRepository? clientProjectRepository,
  ServiceRequestRepository? serviceRequestRepository,
}) {
  return ReflexCamApp(
    authService: authService,
    bookingRepository: bookingRepository ?? _FakeBookingRepository(),
    galleryRepository: _FakeGalleryRepository(),
    adminRepository: adminRepository ?? _FakeAdminRepository(),
    businessRepository: businessRepository ?? _FakeBusinessRepository(),
    clientProjectRepository:
        clientProjectRepository ?? _FakeClientProjectRepository(),
    manualRequestsEnabled: serviceRequestRepository != null,
    serviceRequestRepository: serviceRequestRepository,
  );
}

class _FakeCalendarRepository implements CalendarRepository {
  bool fail = false;
  final Set<int> days = {10};

  @override
  Future<Set<int>> unavailableDays(DateTime month) async {
    if (fail) throw StateError('Servicio no disponible');
    return {...days};
  }

  @override
  Future<void> respond(
    String requestId, {
    required String status,
    required int? quoteAmount,
    required String note,
  }) async {}
}

class _FakeBusinessRepository implements BusinessRepository {
  _FakeBusinessRepository({this.role = 'customer'});

  final String role;

  @override
  Stream<BusinessIdentity> watchIdentity(String uid) => Stream.value(
    BusinessIdentity(businessId: 'grano-de-oro', requestedName: '', role: role),
  );

  @override
  Stream<Business?> watchBusiness(String businessId) => Stream.value(
    const Business(
      id: 'grano-de-oro',
      name: 'Grano de Oro',
      contactEmail: '',
      active: true,
    ),
  );
}

class _FakeClientProjectRepository implements ClientProjectRepository {
  @override
  Stream<List<ClientProjectSummary>> watchProjects(String businessId) =>
      Stream.value(const []);
}

class _MutableBusinessRepository implements BusinessRepository {
  final _changes = StreamController<BusinessIdentity>.broadcast();
  BusinessIdentity _identity = const BusinessIdentity(
    businessId: '',
    requestedName: '',
  );

  void setIdentity(BusinessIdentity identity) {
    _identity = identity;
    _changes.add(identity);
  }

  @override
  Stream<BusinessIdentity> watchIdentity(String uid) async* {
    yield _identity;
    yield* _changes.stream;
  }

  @override
  Stream<Business?> watchBusiness(String businessId) => Stream.value(
    Business(
      id: businessId,
      name: 'El Cafetal verificado',
      contactEmail: '',
      active: true,
    ),
  );

  Future<void> dispose() => _changes.close();
}

class _MutableProjectRepository implements ClientProjectRepository {
  final _changes = StreamController<List<ClientProjectSummary>>.broadcast();
  List<ClientProjectSummary> _projects = [];
  String? lastBusinessId;

  void setProject(ClientProjectSummary? project) {
    setProjects(project == null ? [] : [project]);
  }

  void setProjects(List<ClientProjectSummary> projects) {
    _projects = projects;
    _changes.add(projects);
  }

  @override
  Stream<List<ClientProjectSummary>> watchProjects(String businessId) async* {
    lastBusinessId = businessId;
    yield _projects;
    yield* _changes.stream;
  }

  Future<void> dispose() => _changes.close();
}

class _FakeAuthService implements AuthService {
  _FakeAuthService({this.onCreate});
  final void Function(String)? onCreate;
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> get authStateChanges async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  Future<void> createAccount(
    String email,
    String password,
    String businessName,
  ) async {
    onCreate?.call(businessName);
    _user = AuthUser(uid: 'test-user', email: email);
    _controller.add(_user);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signIn(String email, String password) async {
    _user = AuthUser(uid: 'test-user', email: email);
    _controller.add(_user);
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }

  Future<void> dispose() => _controller.close();
}

class _FakeBookingRepository implements BookingRepository {
  BookingRequest? lastRequest;

  @override
  Future<BookingCheckout> createCheckout(BookingRequest request) async {
    lastRequest = request;
    return BookingCheckout(
      bookingId: 'test-booking',
      reference: 'RFX-test-booking',
      checkoutUrl: Uri.https('checkout.wompi.co', '/p/'),
      totalAmount: 350000,
      depositAmount: 175000,
    );
  }

  @override
  Future<bool> openCheckout(Uri checkoutUrl) async => true;

  @override
  Stream<String> watchPaymentStatus(String bookingId) =>
      Stream<String>.value('pending');
}

class _FakeServiceRequestRepository implements ServiceRequestRepository {
  final _changes = StreamController<List<ServiceRequest>>.broadcast();
  final List<ServiceRequest> _requests = [];
  String? lastBusinessId;

  @override
  Future<String> createRequest(
    String businessId,
    BookingRequest request,
  ) async {
    if (businessId.isEmpty) throw StateError('Negocio pendiente.');
    lastBusinessId = businessId;
    _requests.add(
      ServiceRequest(
        id: 'request',
        businessId: businessId,
        userId: 'client',
        serviceIds: request.serviceIds,
        serviceTitles: request.serviceTitles,
        extraIds: request.extraIds,
        scheduledAt: request.scheduledAt,
        address: request.address,
        logistics: request.logistics,
        status: 'pending',
        quoteAmount: null,
        adminNote: '',
      ),
    );
    _changes.add(List.of(_requests));
    return 'request';
  }

  Stream<List<ServiceRequest>> _watch() async* {
    yield List.of(_requests);
    yield* _changes.stream;
  }

  @override
  Stream<List<ServiceRequest>> watchForBusiness(String businessId) => _watch();

  @override
  Stream<List<ServiceRequest>> watchAll() => _watch();

  @override
  Future<void> updateResponse(
    String requestId, {
    required String status,
    required int? quoteAmount,
    required String note,
  }) async {
    final previous = _requests.single;
    _requests[0] = ServiceRequest(
      id: previous.id,
      businessId: previous.businessId,
      userId: previous.userId,
      serviceIds: previous.serviceIds,
      serviceTitles: previous.serviceTitles,
      extraIds: previous.extraIds,
      scheduledAt: previous.scheduledAt,
      address: previous.address,
      logistics: previous.logistics,
      status: status,
      quoteAmount: quoteAmount,
      adminNote: note,
    );
    _changes.add(List.of(_requests));
  }

  Future<void> dispose() => _changes.close();
}

class _FakeLocationSearchRepository implements LocationSearchRepository {
  String? lastQuery;
  Completer<List<LocationSearchResult>>? pending;
  final result = const LocationSearchResult(
    label: 'Plaza Victoria, Pereira, Colombia',
    location: LatLng(4.81, -75.69),
  );

  @override
  Future<List<LocationSearchResult>> search(String query) async {
    lastQuery = query;
    if (pending != null) return pending!.future;
    return [result];
  }
}

final _testPhoto = GalleryPhoto(
  id: 'p1',
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  ),
);

class _FakeGalleryRepository implements GalleryRepository {
  @override
  Future<List<GallerySession>> listMyGalleries() async => [
    GallerySession(
      bookingId: 'booking-1',
      title: 'Campaña Oro puro',
      category: 'Fotografía',
      scheduledAt: DateTime(2026, 10, 8),
      photos: [_testPhoto],
    ),
    GallerySession(
      bookingId: 'booking-2',
      title: 'Fotografías de producto',
      category: 'Fotografía',
      scheduledAt: DateTime(2026, 2, 18),
      photos: [_testPhoto],
    ),
    GallerySession(
      bookingId: 'booking-3',
      title: 'Reels nueva colección',
      category: 'Video',
      scheduledAt: DateTime(2026, 2, 12),
      photos: [_testPhoto],
    ),
  ];
}

class _BookingCatalogRepository extends _FakeAdminRepository {
  final changes = StreamController<List<AdminService>>.broadcast();

  @override
  Stream<List<AdminService>> watchActiveServices() => changes.stream;

  Future<void> dispose() => changes.close();
}

class _FakeAdminRepository implements AdminRepository {
  _FakeAdminRepository({this.isAdmin = false});

  final bool isAdmin;
  final List<Business> businesses = [];
  @override
  String get currentUserId => 'test-user';

  @override
  Future<AdminContext> getContext() async => AdminContext(
    isAdmin: isAdmin,
    role: isAdmin ? 'super_admin' : null,
    permissions: isAdmin
        ? ['services.manage', 'users.manage', 'projects.manage']
        : [],
    currentUserId: 'test-user',
  );

  @override
  Future<void> seedExistingCatalog() async {}

  @override
  Future<List<AdminService>> listServices() async => [];

  @override
  Future<void> createOrUpdateService(
    AdminService service,
    bool isUpdate,
  ) async {}

  @override
  Future<void> setServiceActive(String id, bool active) async {}

  @override
  Future<void> deleteService(String id) async {}

  @override
  Future<List<AdminUser>> listUsers() async => [];

  @override
  Future<List<AdminUser>> listProjectClients() async => [];

  @override
  Future<void> setUserRole(String uid, String role) async {}

  @override
  Future<void> setUserActive(String uid, bool active) async {}

  @override
  Future<List<AdminProject>> listProjects() async => [];

  @override
  Future<void> createProject({
    required String clientUid,
    required String title,
  }) async {}

  @override
  Future<void> assignProjectBusiness(
    String projectId,
    String businessId,
  ) async {}

  @override
  Future<(AdminProject, List<ProjectHistoryEntry>)> getProjectHistory(
    String projectId,
  ) async => (
    const AdminProject(
      id: 'test-project',
      bookingId: 'test-project',
      clientUid: 'test-user',
      title: 'Proyecto de prueba',
      status: 'active',
      currentPhaseId: 'phase_1',
      phases: [],
    ),
    const <ProjectHistoryEntry>[],
  );

  @override
  Future<void> configureProjectPhases(
    String projectId,
    List<ProjectPhase> phases,
  ) async {}

  @override
  Future<void> updateProjectPhase(
    String projectId,
    String phaseId,
    String status,
    String observation,
  ) async {}

  @override
  Future<void> selectProjectPhase(
    String projectId,
    String phaseId,
    String observation, {
    required bool migrateLegacy,
  }) async {}

  @override
  Future<List<Business>> listBusinesses() async => List.of(businesses);

  @override
  Future<void> saveBusiness({
    String? id,
    required String name,
    required String contactEmail,
    required bool active,
  }) async {
    final business = Business(
      id: id ?? 'business-${businesses.length}',
      name: name,
      contactEmail: contactEmail,
      active: active,
    );
    businesses.removeWhere((existing) => existing.id == business.id);
    businesses.add(business);
  }

  @override
  Future<void> setUserBusiness(String uid, String businessId) async {}

  @override
  Future<void> uploadGalleryPhoto(
    AdminProject project,
    Uint8List image,
  ) async {}

  @override
  Stream<List<AdminService>> watchActiveServices() => Stream.value([
    const AdminService(
      id: 'product_branding',
      title: 'Fotografía de Producto & Branding',
      category: 'Foto estudio',
      description: 'Tomas en alta resolución.',
      price: 350000,
      imageUrl: '',
      deliverable: '30 fotos retocadas',
      active: true,
    ),
  ]);
}

class _ServiceImageRepository extends _FakeAdminRepository {
  String serviceId = 'event_coverage';
  String imageUrl = eventCoverageDefaultImageUrl;

  @override
  Stream<List<AdminService>> watchActiveServices() => Stream.value([
    AdminService(
      id: serviceId,
      title: 'Cobertura de Evento',
      category: 'Fotografía',
      description: 'Eventos',
      price: 250000,
      imageUrl: imageUrl,
      deliverable: 'Galería',
      active: true,
    ),
  ]);
}

class _TimelineAdminRepository extends _FakeAdminRepository {
  AdminProject? project;
  bool? lastMigration;

  @override
  Future<void> assignProjectBusiness(
    String projectId,
    String businessId,
  ) async {
    final current = project!;
    project = AdminProject(
      id: current.id,
      bookingId: current.bookingId,
      clientUid: current.clientUid,
      title: current.title,
      status: current.status,
      currentPhaseId: current.currentPhaseId,
      phases: current.phases,
      progressBasisPoints: current.progressBasisPoints,
      businessId: businessId,
    );
  }

  @override
  Future<List<AdminUser>> listProjectClients() async => [
    const AdminUser(
      uid: 'client',
      email: 'client@example.com',
      displayName: '',
      active: true,
      role: 'customer',
      permissions: [],
      isCurrentUser: false,
    ),
  ];

  @override
  Future<List<AdminProject>> listProjects() async =>
      project == null ? [] : [project!];

  @override
  Future<void> createProject({
    required String clientUid,
    required String title,
  }) async {
    project = _makeProject(title, clientUid, 0);
  }

  @override
  Future<void> selectProjectPhase(
    String projectId,
    String phaseId,
    String observation, {
    required bool migrateLegacy,
  }) async {
    final current = project!;
    lastMigration = migrateLegacy;
    if (migrateLegacy != (current.progressBasisPoints == null)) {
      throw StateError('El proyecto cambió.');
    }
    project = _makeProject(
      current.title,
      current.clientUid,
      standardPhaseIndex(phaseId),
    );
  }

  @override
  Future<(AdminProject, List<ProjectHistoryEntry>)> getProjectHistory(
    String projectId,
  ) async => (project!, <ProjectHistoryEntry>[]);

  AdminProject _makeProject(String title, String clientUid, int selected) {
    final statuses = standardPhaseStatuses(selected);
    return AdminProject(
      id: 'project',
      bookingId: '',
      clientUid: clientUid,
      title: title,
      status: selected == 7 ? 'completed' : 'active',
      currentPhaseId: phaseIdAt(selected),
      progressBasisPoints: standardPhaseBasisPoints[selected],
      phases: [
        for (var index = 0; index < 8; index++)
          ProjectPhase(
            id: phaseIdAt(index),
            title: standardPhaseTitles[index],
            description: '',
            order: index + 1,
            status: statuses[index],
          ),
      ],
    );
  }
}
