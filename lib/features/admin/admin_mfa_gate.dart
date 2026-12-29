import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/api_client.dart';
import '../../core/auth/token_storage.dart';
import '../operations/operations_screens.dart';

enum _Stage { loading, setup, pending, verify, ready, error }

class AdminMfaGate extends ConsumerStatefulWidget {
  const AdminMfaGate({super.key});
  @override
  ConsumerState<AdminMfaGate> createState() => _AdminMfaGateState();
}

class _AdminMfaGateState extends ConsumerState<AdminMfaGate> {
  final setupCode = TextEditingController();
  final otp = TextEditingController();
  _Stage stage = _Stage.loading;
  String? secret;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    setupCode.dispose();
    otp.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() { stage = _Stage.loading; error = null; });
    try {
      final response = await ref.read(apiClientProvider).dio.get<Map<String, dynamic>>('/admin-mfa/status');
      final data = response.data;
      if (data == null || data['verified'] is! bool || data['enrolled'] is! bool || data['pending'] is! bool) {
        throw const FormatException('Invalid authenticator status.');
      }
      if (!mounted) return;
      setState(() {
        stage = data['verified'] == true ? _Stage.ready
            : data['enrolled'] == true ? _Stage.verify
            : data['pending'] == true ? _Stage.pending : _Stage.setup;
      });
    } catch (e) {
      if (mounted) setState(() { error = apiError(e); stage = _Stage.error; });
    }
  }

  Future<void> begin() async {
    final code = setupCode.text.trim();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(code)) {
      setState(() => error = 'Enter the setup code provided by your administrator.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final response = await ref.read(apiClientProvider).dio.post<Map<String, dynamic>>(
        '/admin-mfa/enrollment', data: {'code': code});
      final value = response.data?['secret'];
      if (value is! String || !RegExp(r'^[A-Z2-7]+=*$').hasMatch(value)) {
        throw const FormatException('Invalid authenticator setup response.');
      }
      setupCode.clear();
      if (mounted) setState(() { secret = value; stage = _Stage.pending; });
    } catch (e) {
      if (mounted) setState(() => error = apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verify() async {
    final code = otp.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() => error = 'Enter the six-digit authenticator code.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final path = stage == _Stage.pending ? '/admin-mfa/enrollment/confirm' : '/admin-mfa/verify';
      final response = await ref.read(apiClientProvider).dio.post<Map<String, dynamic>>(path, data: {'code': code});
      final token = response.data?['adminSession'];
      if (token is! String || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token)) {
        throw const FormatException('Invalid administrator session.');
      }
      await TokenStorage().saveAdminSession(token);
      otp.clear();
      if (mounted) setState(() { secret = null; stage = _Stage.ready; });
    } catch (e) {
      if (mounted) setState(() => error = apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (stage == _Stage.ready) return const AdminScreen();
    return Scaffold(
      appBar: AppBar(title: const Text('Administrator verification')),
      body: stage == _Stage.loading ? const Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (stage == _Stage.error)
            OutlinedButton(onPressed: load, child: const Text('Retry')),
          if (stage == _Stage.setup) ...[
            const Text('Request a one-time setup code from a trusted administrator.'),
            TextField(controller: setupCode, obscureText: true, autocorrect: false,
              enableSuggestions: false, decoration: const InputDecoration(labelText: 'Setup code')),
            const SizedBox(height: 16),
            FilledButton(onPressed: busy ? null : begin, child: const Text('Set up authenticator')),
          ],
          if (stage == _Stage.pending || stage == _Stage.verify) ...[
            if (stage == _Stage.pending) ...[
              if (secret != null) ...[
                const Text('Add an account manually in your authenticator app using this secret. Do not share it.'),
                const SizedBox(height: 12),
                SelectableText(secret!, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
              ] else
                const Text('Enter a code from the authenticator you set up. If you lost its secret, ask an administrator to reset your setup.'),
            ] else
              const Text('Enter the current code from your authenticator app.'),
            TextField(controller: otp, keyboardType: TextInputType.number, obscureText: true,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              decoration: const InputDecoration(labelText: 'Authenticator code')),
            const SizedBox(height: 16),
            FilledButton(onPressed: busy ? null : verify, child: const Text('Verify')),
          ],
          if (error != null) ...[
            const SizedBox(height: 16),
            Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }
}
