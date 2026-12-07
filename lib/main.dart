import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'reflexcam_app.dart';
import 'screens/startup_animation.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FirebaseBootstrap());
}

class FirebaseBootstrap extends StatefulWidget {
  const FirebaseBootstrap({this.initializeSession, this.app, super.key});

  final Future<bool> Function()? initializeSession;
  final Widget? app;

  @override
  State<FirebaseBootstrap> createState() => _FirebaseBootstrapState();
}

class _FirebaseBootstrapState extends State<FirebaseBootstrap> {
  bool _animationComplete = false;
  late final Future<bool> _initialization = Future<bool>.sync(
    widget.initializeSession ?? _initializeSession,
  );

  Future<bool> _initializeSession() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    final user = await FirebaseAuth.instance.authStateChanges().first;
    return user != null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MaterialApp(
            home: Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'No se pudo iniciar Firebase o comprobar la sesión.',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        SelectableText(snapshot.error.toString()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            home: Scaffold(body: Center(child: CircularProgressIndicator())),
          );
        }

        if (snapshot.data != true && !_animationComplete) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: StartupAnimation(
              onComplete: () => setState(() => _animationComplete = true),
            ),
          );
        }

        return widget.app ?? const ReflexCamApp();
      },
    );
  }
}
