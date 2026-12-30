import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../../core/services/device_channel.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/bar_link.dart';

/// This device as the register, a kitchen or the administration of the bar. It is the very same
/// page a TV or a laptop opens, so every screen always looks and works the same.
class BarScreen extends StatefulWidget {
  const BarScreen({super.key});

  @override
  State<BarScreen> createState() => _BarScreenState();
}

class _BarScreenState extends State<BarScreen> {
  late final WebViewController _web;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    unawaited(DeviceChannel.keepScreenOn(true));

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _update(() => _loading = false),
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? false) _update(() => _failed = true);
          },
          onNavigationRequest: (request) {
            final url = Uri.parse(request.url);
            if (url.host == _host) return NavigationDecision.navigate;
            // Sharing the invitation to the bar.
            if (url.host == 'wa.me') {
              unawaited(launchUrl(url, mode: LaunchMode.externalApplication));
            }
            return NavigationDecision.prevent;
          },
          // "Salir" in the page goes to the start of the PWA: here it means back to this app.
          onUrlChange: (change) {
            final url = Uri.tryParse(change.url ?? '');
            if (url != null && url.host == _host && !_isPanel(url.path)) _leave();
          },
        ),
      )
      ..loadRequest(Uri.parse(kBarScreenUrl));
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      // The new order chime has to sound without anybody touching the screen first.
      unawaited(platform.setMediaPlaybackRequiresUserGesture(false));
    }
  }

  static final _host = Uri.parse(kBarScreenUrl).host;
  static final _start = Uri.parse(kBarScreenUrl).path;

  bool _isPanel(String path) => path == _start || path.startsWith(kAdminPath);

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  void _leave() {
    if (mounted && context.canPop()) context.pop();
  }

  /// The sections of the panel are pages: the back button goes through them before leaving.
  Future<void> _back() async {
    if (!_failed && await _web.canGoBack()) {
      await _web.goBack();
    } else {
      _leave();
    }
  }

  void _retry() {
    setState(() {
      _failed = false;
      _loading = true;
    });
    unawaited(_web.loadRequest(Uri.parse(kBarScreenUrl)));
  }

  @override
  void dispose() {
    unawaited(DeviceChannel.keepScreenOn(false));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              if (!_failed) WebViewWidget(controller: _web),
              if (_failed)
                _NoConnection(onRetry: _retry, onLeave: _leave)
              else if (_loading)
                const Center(child: CircularProgressIndicator(color: AppColors.primary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoConnection extends StatelessWidget {
  const _NoConnection({required this.onRetry, required this.onLeave});

  final VoidCallback onRetry;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    TextStyle text(double size, FontWeight weight, Color? color) =>
        TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sin conexión a internet',
              style: text(20, FontWeight.w800, scheme.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              'La pantalla de la barra necesita internet para recibir los pedidos.',
              textAlign: TextAlign.center,
              style: text(14, FontWeight.w400, scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                minimumSize: const Size(220, 48),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: Text('Intentar de nuevo', style: text(15, FontWeight.w800, null)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onLeave,
              child: Text('Salir', style: text(14, FontWeight.w700, scheme.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}
