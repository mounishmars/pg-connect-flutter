import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/auth/auth_controller.dart';
import '../core/api/api_client.dart';
import '../features/auth/login_screen.dart';
import '../features/customer/customer_shell.dart';
import '../features/owner/owner_entry.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createRouter(AuthState auth) => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: auth.isAuthenticated
      ? (ownerApp ? '/owner' : '/customer')
      : '/login',
  redirect: (context, state) {
    final location = state.matchedLocation.toLowerCase();
    final onLogin = location == '/login';
    if (!auth.isAuthenticated && !onLogin) return '/login';
    if (auth.isAuthenticated && ownerApp && location != '/owner') return '/owner';
    if (auth.isAuthenticated && !ownerApp && location == '/owner') return '/customer';
    if (auth.isAuthenticated && onLogin) {
      return ownerApp ? '/owner' : '/customer';
    }
    return null;
  },
  routes: [
    GoRoute(path: '/login', caseSensitive: false, builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/customer', caseSensitive: false, builder: (_, __) => const CustomerShell()),
    if (ownerApp) GoRoute(path: '/owner', caseSensitive: false, builder: (_, __) => const OwnerEntry()),
  ],
);
