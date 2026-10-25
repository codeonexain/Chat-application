import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/relay_text_field.dart';
import '../auth/auth_screen.dart';
import 'settings_screen.dart';

class DataScreen extends StatefulWidget {
  const DataScreen({super.key});

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  final _password = TextEditingController();
  final _transferCode = TextEditingController();
  String? _exportPath;
  String? _transferHint;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _transferCode.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final bytes =
          await context.read<AuthController>().service.exportAccount();
      String pathLabel;
      if (kIsWeb) {
        pathLabel = 'Downloaded ${bytes.length} bytes (web)';
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final file = File(
          '${dir.path}/relay-export-${DateTime.now().millisecondsSinceEpoch}.json',
        );
        await file.writeAsBytes(bytes);
        pathLabel = file.path;
        // Validate JSON lightly
        jsonDecode(utf8.decode(bytes));
      }
      if (mounted) {
        setState(() => _exportPath = pathLabel);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export saved: $pathLabel')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createTransfer() async {
    setState(() => _busy = true);
    try {
      final pack = await context.read<ChatApi>().createTransferPackage();
      final code = pack['code'] as String? ?? '';
      final hint = pack['code_hint'] as String? ?? '';
      if (!mounted) return;
      setState(() => _transferHint = 'Code $hint · expires ${pack['expires_at']}');
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Transfer code'),
          content: SelectableText(
            code.isEmpty
                ? 'Package ${pack['id']} created'
                : 'Enter this code on the other device:\n\n$code\n\n'
                    'Restricted chats are skipped. This is JSON export/import, '
                    'not a WhatsApp-style phone move.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Transfer failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redeemTransfer() async {
    final codeCtrl = _transferCode;
    codeCtrl.clear();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Redeem transfer'),
        content: TextField(
          controller: codeCtrl,
          decoration: const InputDecoration(
            labelText: 'Transfer code',
            hintText: 'ABCDEF…',
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Redeem'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final pack = await context.read<ChatApi>().redeemTransferPackage(
            codeCtrl.text.trim(),
            deviceLabel: 'flutter-${Platform.operatingSystem}',
          );
      if (!mounted) return;
      final chats = (pack['payload'] as Map?)?['chats'];
      final n = chats is List ? chats.length : 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Redeemed · $n chats in payload (status ${pack['status']})',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Redeem failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'Your account enters a deletion grace period. Enter your password to confirm.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password required')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthController>().deleteAccount(_password.text);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthScreen()),
        (_) => false,
      );
    } catch (_) {
      if (!mounted) return;
      final err = context.read<AuthController>().error ?? 'Delete failed';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text(
                    'Storage and data',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SettingsPanel(
                children: [
                  ListTile(
                    leading: const Icon(Icons.download_outlined),
                    title: const Text('Export account data'),
                    subtitle: Text(
                      _exportPath ?? 'Download a JSON archive of your metadata',
                    ),
                    onTap: _busy ? null : _export,
                  ),
                  ListTile(
                    leading: const Icon(Icons.phonelink_setup_outlined),
                    title: const Text('Create transfer package'),
                    subtitle: Text(
                      _transferHint ??
                          'JSON chat package + redeem code (not phone-to-phone move)',
                    ),
                    onTap: _busy ? null : _createTransfer,
                  ),
                  ListTile(
                    leading: const Icon(Icons.qr_code_outlined),
                    title: const Text('Redeem transfer code'),
                    subtitle: const Text('Import package on this install'),
                    onTap: _busy ? null : _redeemTransfer,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Delete account',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.danger,
                    ),
              ),
              const SizedBox(height: 8),
              SettingsPanel(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        RelayTextField(
                          controller: _password,
                          label: 'Confirm with password',
                          obscure: true,
                          prefixIcon: Icons.lock_outline,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.danger,
                          ),
                          onPressed: _busy ? null : _delete,
                          child: const Text('Delete my account'),
                        ),
                      ],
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
