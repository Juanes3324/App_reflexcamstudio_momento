import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openSupportContact(BuildContext context) async {
  try {
    final opened = await launchUrl(
      Uri.https('wa.me', '/573216621901'),
      mode: LaunchMode.externalApplication,
    );
    if (opened) return;
  } catch (error) {
    debugPrint('No se pudo abrir WhatsApp: $error');
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo abrir WhatsApp. Escríbenos al +57 321 662 1901.',
        ),
      ),
    );
}
