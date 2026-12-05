import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

class StartupAnimation extends StatefulWidget {
  const StartupAnimation({required this.onComplete, super.key});

  final VoidCallback onComplete;

  @override
  State<StartupAnimation> createState() => _StartupAnimationState();
}

class _StartupAnimationState extends State<StartupAnimation> {
  WebViewController? _controller;
  Timer? _timeout;
  String? _error;
  bool _started = false;
  bool _completed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _complete());
      return;
    }
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _complete());
      return;
    }
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      PlatformWebViewControllerCreationParams params =
          const PlatformWebViewControllerCreationParams();
      if (Platform.isIOS) {
        params = WebKitWebViewControllerCreationParams(
          mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
          allowsInlineMediaPlayback: true,
        );
      }
      final controller = WebViewController.fromPlatformCreationParams(params);
      if (controller.platform is AndroidWebViewController) {
        await (controller.platform as AndroidWebViewController)
            .setMediaPlaybackRequiresUserGesture(false);
      }
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setBackgroundColor(const Color(0xFF05070D));
      await controller.addJavaScriptChannel(
        'StartupBridge',
        onMessageReceived: (message) {
          if (message.message == 'complete') {
            _complete();
          } else {
            _fail(message.message);
          }
        },
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) => request.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) {
              _fail('No se pudo cargar la animación: ${error.description}');
            }
          },
        ),
      );
      var html = await rootBundle.loadString(
        'assets/images/logo_animation.html',
      );
      html = html.replaceAll(RegExp(r'<link[^>]*>'), '');
      html = html.replaceFirst('</body>', '''
<style>#start,#ui { display: none !important; }</style>
<script>
(async () => {
  try {
    ctx = new (window.AudioContext || window.webkitAudioContext)();
    await Promise.race([
      ctx.resume(),
      new Promise((_, reject) => setTimeout(() => reject(new Error('El dispositivo bloqueó el sonido.')), 3000))
    ]);
    if (ctx.state !== 'running') throw new Error('El dispositivo bloqueó el sonido.');
    await loadCry();
    if (!cryBuf) throw new Error('No se pudo cargar el canto del águila.');
    await play();
    StartupBridge.postMessage('complete');
  } catch (error) {
    StartupBridge.postMessage('No se pudo reproducir la animación: ' + error.message);
  }
})();
</script></body>''');
      if (!mounted || _completed) return;
      setState(() => _controller = controller);
      _timeout = Timer(
        const Duration(seconds: 15),
        () => _fail('La animación tardó demasiado en iniciarse.'),
      );
      await controller.loadHtmlString(html);
    } catch (error, stackTrace) {
      debugPrint('Error al iniciar la animación: $error\n$stackTrace');
      _fail('No se pudo iniciar la animación: $error');
    }
  }

  void _complete() {
    if (!mounted || _completed) return;
    _completed = true;
    _timeout?.cancel();
    widget.onComplete();
  }

  void _fail(String message) {
    if (!mounted || _completed || _error != null) return;
    _timeout?.cancel();
    setState(() => _error = message);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final error = _error;
    return Scaffold(
      backgroundColor: const Color(0xFF05070D),
      body: SafeArea(
        child: Stack(
          children: [
            if (controller != null && error == null)
              WebViewWidget(controller: controller)
            else if (error == null)
              const Center(child: CircularProgressIndicator()),
            if (error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                      TextButton(
                        onPressed: _complete,
                        child: const Text('Continuar'),
                      ),
                    ],
                  ),
                ),
              )
            else
              Positioned(
                top: 8,
                right: 12,
                child: TextButton(
                  onPressed: _complete,
                  child: const Text('Omitir'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
