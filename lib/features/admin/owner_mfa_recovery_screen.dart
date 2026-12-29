import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/api_client.dart';

class OwnerMfaRecoveryScreen extends ConsumerStatefulWidget {
  const OwnerMfaRecoveryScreen({super.key});
  @override
  ConsumerState<OwnerMfaRecoveryScreen> createState() => _OwnerMfaRecoveryScreenState();
}

class _OwnerMfaRecoveryScreenState extends ConsumerState<OwnerMfaRecoveryScreen> {
  final phone = TextEditingController();
  Map<String, dynamic>? account;
  String? message;
  bool busy = false;

  @override
  void dispose() { phone.dispose(); super.dispose(); }

  Future<void> lookup() async {
    final number = phone.text.trim();
    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(number)) {
      setState(() { account = null; message = 'Enter a phone number with country code.'; });
      return;
    }
    setState(() { busy = true; account = null; message = null; });
    try {
      final response = await ref.read(apiClientProvider).dio.post<Map<String, dynamic>>(
        '/admin/owner-mfa/lookup', data: {'phone': number});
      final data = response.data;
      if (data == null || data['id'] is! String || data['fullName'] is! String || data['isOwner'] is! bool) {
        throw const FormatException('Invalid account response.');
      }
      if (mounted) {
        setState(() {
          if (phone.text.trim() == number) {
            account = data;
          } else {
            message = 'Phone number changed. Search again.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => message = e is DioException && e.response?.statusCode == 404
            ? 'No active account was found for this number.' : apiError(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reset() async {
    final target = account;
    if (target == null) return;
    final verified = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Reset owner authenticator?'),
      content: Text('Only continue after independently verifying ${target['fullName']}’s identity. Existing owner sessions will be revoked.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Identity verified; reset')),
      ],
    ));
    if (verified != true || !mounted) return;
    setState(() { busy = true; message = null; });
    try {
      await ref.read(apiClientProvider).dio.post<void>('/admin/owner-mfa/${target['id']}/reset',
        data: {'identityVerified': true});
      if (mounted) setState(() => message = 'Authenticator reset. The owner can set it up again.');
    } catch (e) {
      if (mounted) setState(() => message = apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Owner authenticator recovery')),
    body: ListView(padding: const EdgeInsets.all(24), children: [
      const Text('Find the owner, then verify their identity outside the app before resetting their authenticator.'),
      TextField(controller: phone, keyboardType: TextInputType.phone,
        onChanged: (_) { if (account != null) setState(() => account = null); },
        decoration: const InputDecoration(labelText: 'Phone with country code')),
      const SizedBox(height: 16),
      FilledButton(onPressed: busy ? null : lookup, child: const Text('Find account')),
      if (account != null) ...[
        const SizedBox(height: 24),
        Text(account!['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
        if (account!['isOwner'] == true)
          OutlinedButton(onPressed: busy ? null : reset, child: const Text('Reset authenticator'))
        else
          const Text('This account is not an approved owner.'),
      ],
      if (message != null) ...[const SizedBox(height: 16), Text(message!)],
    ]),
  );
}
