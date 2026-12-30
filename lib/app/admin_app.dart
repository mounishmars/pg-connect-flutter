import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/api_client.dart';
import '../core/auth/auth_controller.dart';
import '../core/theme/app_theme.dart';
import '../features/admin/admin_mfa_gate.dart';
import '../features/auth/login_screen.dart';
import '../features/operations/operations_screens.dart';

class AdminApp extends ConsumerWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return MaterialApp(
      title: 'PG Connect Admin',
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      home: auth.loading ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : !auth.isAuthenticated ? const LoginScreen()
          : _AdminHome(isAdmin: auth.isAdmin),
    );
  }
}

class _AdminHome extends ConsumerStatefulWidget {
  const _AdminHome({required this.isAdmin});
  final bool isAdmin;
  @override
  ConsumerState<_AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends ConsumerState<_AdminHome> {
  bool busy = false;
  int verificationGeneration = 0;
  Future<void> signOut() async {
    setState(() => busy = true);
    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiError(error))));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('PG Connect Admin'),
      actions: [
        if (firebaseAuthEnabled && widget.isAdmin)
          TextButton(onPressed: busy ? null : () => setState(() => verificationGeneration++),
            child: const Text('Recheck')),
        TextButton(onPressed: busy ? null : signOut, child: const Text('Sign out')),
      ]),
    body: widget.isAdmin
        ? (firebaseAuthEnabled ? AdminMfaGate(key: ValueKey(verificationGeneration)) : const AdminScreen())
        : const Center(child: Padding(padding: EdgeInsets.all(24),
            child: Text('This account does not have administrator access.'))),
  );
}
