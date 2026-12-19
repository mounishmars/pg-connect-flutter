import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/customer/customer_shell.dart';
import '../features/owner/owner_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createRouter(AuthState auth) => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: auth.isAuthenticated
      ? (auth.role == UserRole.owner ? '/owner' : '/customer')
      : '/login',
  redirect: (context, state) {
    final location = state.matchedLocation.toLowerCase();
    final onLogin = location == '/login';
    if (!auth.isAuthenticated && !onLogin) return '/login';
    if (auth.isAuthenticated && auth.role != UserRole.owner && location == '/owner') return '/customer';
    if (auth.isAuthenticated && onLogin) {
      return auth.role == UserRole.owner ? '/owner' : '/customer';
    }
    return null;
  },
  routes: [
    GoRoute(path: '/login', caseSensitive: false, builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/customer', caseSensitive: false, builder: (_, __) => const CustomerShell()),
    GoRoute(path: '/owner', caseSensitive: false, builder: (_, __) => const OwnerShell()),
  ],
);
