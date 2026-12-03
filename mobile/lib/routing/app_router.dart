import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/domain/auth_user.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/session_screen.dart';
import '../features/coordination/presentation/screens/new_request_screen.dart';
import '../features/coordination/presentation/screens/request_detail_screen.dart';
import '../features/coordination/presentation/screens/request_list_screen.dart';
import '../features/coordination/presentation/screens/work_home_screen.dart';
import '../features/coordination/presentation/screens/work_list_screen.dart';
import 'role_shell.dart';

abstract final class AppRouteNames {
  static const login = 'login';
  static const session = 'session';
  static const requestDetail = 'requestDetail';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  final rootNavigator = GlobalKey<NavigatorState>();
  ref.listen(authControllerProvider, (_, _) => refresh.value++);
  final router = GoRouter(
    navigatorKey: rootNavigator,
    initialLocation: '/login',
    refreshListenable: refresh,
    redirect: (context, route) {
      final auth = ref.read(authControllerProvider);
      final path = route.uri.path;
      final user = auth.user;
      final String destination;
      if (auth.status == AuthStatus.restoring) {
        destination = '/session';
      } else if (user == null) {
        destination = '/login';
      } else if (user.role == UserRole.admin) {
        destination = '/admin';
      } else if (route.topRoute?.name == AppRouteNames.requestDetail) {
        final id = int.tryParse(route.pathParameters['requestId'] ?? '');
        destination = user.role != UserRole.attendant
            ? RoleTab.home.path
            : id == null || id < 1
            ? RoleTab.requests.path
            : path;
      } else {
        final tabs = RoleTab.forRole(user.role);
        destination = tabs.any((tab) => tab.path == path)
            ? path
            : RoleTab.home.path;
      }
      return path == destination ? null : destination;
    },
    routes: [
      GoRoute(
        path: '/login',
        name: AppRouteNames.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/session',
        name: AppRouteNames.session,
        builder: (context, state) => const SessionScreen(),
      ),
      GoRoute(
        path: '/admin',
        name: 'admin',
        builder: (context, state) => const SessionScreen(admin: true),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final user = ref.read(authControllerProvider).user;
          if (user == null) return const SizedBox.shrink();
          final path = state.topRoute?.name == AppRouteNames.requestDetail
              ? RoleTab.requests.path
              : state.uri.path;
          return RoleShell(
            tabs: RoleTab.forRole(user.role),
            path: path,
            statusBarBackground: path == RoleTab.requests.path
                ? RequestListScreen.headerColor
                : null,
            child: child,
          );
        },
        routes: [
          for (final tab in RoleTab.values)
            GoRoute(
              path: tab.path,
              name: tab.name,
              builder: (context, state) => switch (tab) {
                RoleTab.home => const WorkHomeScreen(),
                RoleTab.requests => RequestListScreen(
                  onRequestSelected: (id) => context.pushNamed<void>(
                    AppRouteNames.requestDetail,
                    pathParameters: {'requestId': '$id'},
                  ),
                ),
                RoleTab.tasks => const WorkListScreen(),
                RoleTab.profile => const SessionScreen(),
                RoleTab.newRequest => const NewRequestScreen(),
              },
              routes: [
                if (tab == RoleTab.requests)
                  GoRoute(
                    parentNavigatorKey: rootNavigator,
                    path: ':requestId',
                    name: AppRouteNames.requestDetail,
                    builder: (context, state) => RequestDetailScreen(
                      requestId: int.parse(state.pathParameters['requestId']!),
                    ),
                  ),
              ],
            ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
