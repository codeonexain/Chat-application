import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../home/main_shell.dart';

/// Scans `relay://link?code=…` QR from another signed-in device.
class LinkDeviceScanScreen extends StatefulWidget {
  const LinkDeviceScanScreen({super.key});

  @override
  State<LinkDeviceScanScreen> createState() => _LinkDeviceScanScreenState();
}

class _LinkDeviceScanScreenState extends State<LinkDeviceScanScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy) return;
    final raw = capture.barcodes.isEmpty
        ? null
        : capture.barcodes.first.rawValue;
    if (raw == null || raw.isEmpty) return;
    final code = _extractCode(raw);
    if (code == null) {
      setState(() => _error = 'Not a Relay link QR');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final ok = await auth.linkWithCode(code);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = auth.error ?? 'Link failed';
      });
      return;
    }
    await chat.loadFor(auth.user!);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShell()),
      (_) => false,
    );
  }

  String? _extractCode(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'relay' && uri.host == 'link') {
      final c = uri.queryParameters['code'];
      if (c != null && c.isNotEmpty) return c;
    }
    // Plain code pasted into QR generators.
    final trimmed = raw.trim().toUpperCase();
    if (RegExp(r'^[A-F0-9]{12}$').hasMatch(trimmed)) return trimmed;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Text(
                      'Scan link QR',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(onDetect: _onDetect),
                      if (_busy)
                        const ColoredBox(
                          color: Colors.black45,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                    ],
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Point at the QR on your other device (Settings → Devices → Link).',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.mute),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
