import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import 'owner_mfa_gate.dart';
import 'owner_shell.dart';
import 'owner_verification_screens.dart';

class OwnerEntry extends ConsumerStatefulWidget {
  const OwnerEntry({super.key});
  @override
  ConsumerState<OwnerEntry> createState() => _OwnerEntryState();
}

class _OwnerEntryState extends ConsumerState<OwnerEntry> {
  bool busy = false;
  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiError(error))));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth=ref.watch(authControllerProvider);
    final generation=ref.watch(ownerMfaGenerationProvider);
    if (auth.ownerId != null) {
      return firebaseAuthEnabled ? OwnerMfaGate(key: ValueKey(generation)) : const OwnerShell();
    }
    final pending=auth.ownerApplicationStatus == 'PENDING';
    final rejected=auth.ownerApplicationStatus == 'REJECTED';
    return Scaffold(
      appBar: AppBar(title: const Text('PG Connect Owner')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Text(pending ? 'Application under review'
            : rejected ? 'Application not approved' : 'Apply for owner access',
          style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text(pending ? 'Your documents are waiting for administrator review.'
            : rejected ? 'You can submit a new application 24 hours after rejection.'
            : 'Provide business and property documents for administrator review.'),
        const SizedBox(height: 16),
        if (!pending) FilledButton(onPressed: busy ? null : () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => OwnerVerificationForm(displayName: auth.displayName))),
          child: Text(rejected ? 'Submit another application' : 'Start application')),
        OutlinedButton(onPressed: busy ? null : () => run(ref.read(authControllerProvider.notifier).refreshProfile),
          child: const Text('Refresh application status')),
        OutlinedButton(onPressed: busy ? null : () => run(ref.read(authControllerProvider.notifier).signOut),
          child: const Text('Sign out')),
      ]),
    );
  }
}
