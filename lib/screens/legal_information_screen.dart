import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/reflex_widgets.dart';

class LegalInformationScreen extends StatelessWidget {
  const LegalInformationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Privacidad y términos'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Privacidad'),
              Tab(text: 'Términos'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_PrivacyDocument(), _TermsDocument()],
        ),
      ),
    );
  }
}

class _PrivacyDocument extends StatelessWidget {
  const _PrivacyDocument();

  @override
  Widget build(BuildContext context) {
    return const _LegalDocument(
      documentKey: ValueKey('privacy-document'),
      sections: [
        _LegalSection(
          title: 'Qué información se utiliza',
          body: 'Para operar tu cuenta podemos tratar tu correo, nombre y datos del negocio, servicios solicitados, fechas, cotizaciones, estado de proyectos y comunicaciones relacionadas. Si indicas una locación externa, también se utiliza la dirección y, si la compartes, su ubicación.',
        ),
        _LegalSection(
          title: 'Para qué se utiliza',
          body: 'La información permite administrar tu cuenta y la aprobación del negocio, preparar solicitudes y cotizaciones, coordinar sesiones, mostrar el avance de proyectos y entregarte soporte. La fecha solicitada no se considera confirmada hasta que Reflexcam lo comunique.',
        ),
        _LegalSection(
          title: 'Proveedores y ubicación',
          body: 'La aplicación utiliza Firebase Authentication y Cloud Firestore para la cuenta y la información del servicio. Cuando se habilita la integración, Reflexcam consulta Google Calendar para verificar la disponibilidad y registra allí la sesión aprobada. Si eliges buscar una dirección, el texto de búsqueda y la solicitud de red pueden ser recibidos por Photon, un servicio público de búsqueda de lugares. Los mapas pueden comunicar datos de conexión a sus proveedores. La ubicación del dispositivo es opcional, se solicita al usar esa función y no se rastrea en segundo plano.',
        ),
        _LegalSection(
          title: 'Acceso y cuidado de la información',
          body: 'El equipo autorizado puede consultar la información necesaria para atender el servicio. Mantén tus credenciales privadas y evita incluir datos sensibles innecesarios en las indicaciones de logística. El acceso a los datos depende de la configuración activa de la cuenta y del proyecto.',
        ),
        _LegalSection(
          title: 'Conservación y solicitudes',
          body: 'La aplicación no informa un plazo específico de conservación ni un canal de privacidad dentro de esta pantalla. Para solicitar información, corrección o eliminación de datos, contacta a Reflexcam por sus canales oficiales. Los datos pueden conservarse cuando sea necesario para gestionar el servicio o cumplir obligaciones aplicables.',
        ),
      ],
    );
  }
}

class _TermsDocument extends StatelessWidget {
  const _TermsDocument();

  @override
  Widget build(BuildContext context) {
    return const _LegalDocument(
      documentKey: ValueKey('terms-document'),
      sections: [
        _LegalSection(
          title: 'Solicitudes y confirmación',
          body: 'Enviar una solicitud permite al estudio revisar los servicios, la fecha y la locación que indicaste. No bloquea la fecha ni confirma por sí sola una reserva. La sesión queda confirmada únicamente cuando Reflexcam te lo comunique.',
        ),
        _LegalSection(
          title: 'Cotizaciones y pagos',
          body: 'En el flujo de solicitudes manuales, el importe mostrado es orientativo: no se realiza un cobro ni se confirma automáticamente la fecha. Si se habilita un medio de pago, revisa el valor, el anticipo y las condiciones que se muestren antes de pagar.',
        ),
        _LegalSection(
          title: 'Información que proporcionas',
          body: 'Asegúrate de que los datos de contacto, servicios, fecha, dirección e indicaciones sean correctos y estén actualizados. La ubicación del dispositivo es opcional; también puedes escribir una dirección sin usar el mapa.',
        ),
        _LegalSection(
          title: 'Cancelaciones y cambios',
          body: 'Esta aplicación no especifica plazos, cargos ni condiciones de reembolso para cancelaciones o cambios. Solicita al estudio las condiciones aplicables y su confirmación por escrito antes de aceptar una cotización o realizar un pago.',
        ),
        _LegalSection(
          title: 'Uso de la cuenta',
          body: 'Utiliza únicamente la cuenta y la información del negocio que te hayan sido asignadas. Notifica a Reflexcam si detectas un acceso no autorizado o información incorrecta en tu perfil.',
        ),
      ],
    );
  }
}

class _LegalDocument extends StatelessWidget {
  const _LegalDocument({required this.documentKey, required this.sections});

  final Key documentKey;
  final List<_LegalSection> sections;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: documentKey,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: [
        const SurfaceCard(
          borderColor: ReflexColors.orange,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: ReflexColors.orangeLight,
                size: 20,
              ),
              SizedBox(width: 11),
              Expanded(
                child: Text(
                  'Información general. Reflexcam debe completar el responsable legal, el canal de contacto, los plazos de conservación y las condiciones comerciales antes de tratar este contenido como documento legal definitivo.',
                  style: TextStyle(
                    color: ReflexColors.text,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final section in sections) ...[
          _LegalSectionContent(section: section),
          const SizedBox(height: 19),
        ],
      ],
    );
  }
}

class _LegalSection {
  const _LegalSection({required this.title, required this.body});

  final String title;
  final String body;
}

class _LegalSectionContent extends StatelessWidget {
  const _LegalSectionContent({required this.section});

  final _LegalSection section;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          section.title,
          style: const TextStyle(
            color: ReflexColors.text,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          section.body,
          style: const TextStyle(
            color: ReflexColors.muted,
            fontSize: 13,
            height: 1.55,
          ),
        ),
      ],
    );
  }
}
