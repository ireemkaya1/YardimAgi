import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/domain/auth_user.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/session_screen.dart';
import '../features/coordination/presentation/request_list_filters.dart';
import '../features/coordination/presentation/screens/attendant_home_screen.dart';
import '../features/coordination/presentation/screens/delivery_confirmation_scanner_screen.dart';
import '../features/coordination/presentation/screens/delivery_qr_screens.dart';
import '../features/coordination/presentation/screens/new_request_screen.dart';
import '../features/coordination/presentation/screens/request_detail_screen.dart';
import '../features/coordination/presentation/screens/request_list_screen.dart';
import '../features/coordination/presentation/screens/volunteer_home_screen.dart';
import '../features/coordination/presentation/screens/volunteer_personal_task_detail_screen.dart';
import '../features/coordination/presentation/screens/volunteer_task_detail_screen.dart';
import '../features/coordination/presentation/screens/volunteer_task_list_screen.dart';
import 'role_shell.dart';

abstract final class AppRouteNames {
  static const login = 'login';
  static const session = 'session';
  static const requestDetail = 'requestDetail';
  static const deliveryConfirmation = 'deliveryConfirmation';
  static const volunteerTaskDetail = 'volunteerTaskDetail';
  static const volunteerPersonalTaskDetail = 'volunteerPersonalTaskDetail';
  static const pickupQr = 'pickupQr';
  static const dropoffQr = 'dropoffQr';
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
      final name = route.topRoute?.name;
      final user = auth.authenticatedUser;
      final String destination;
      if (auth.status == AuthStatus.restoring) {
        destination = '/session';
      } else if (user == null) {
        destination = '/login';
      } else if (user.role == UserRole.admin) {
        destination = '/admin';
      } else if (name == AppRouteNames.deliveryConfirmation) {
        destination = user.role == UserRole.attendant
            ? path
            : RoleTab.home.path;
      } else if (name == AppRouteNames.requestDetail) {
        final id = int.tryParse(route.pathParameters['requestId'] ?? '');
        destination = user.role != UserRole.attendant
            ? RoleTab.home.path
            : id == null || id < 1
            ? RoleTab.requests.path
            : path;
      } else if (const {
        AppRouteNames.volunteerTaskDetail,
        AppRouteNames.volunteerPersonalTaskDetail,
        AppRouteNames.pickupQr,
        AppRouteNames.dropoffQr,
      }.contains(name)) {
        final personal = name != AppRouteNames.volunteerTaskDetail;
        final id = int.tryParse(
          route.pathParameters[personal ? 'deliveryId' : 'requestId'] ?? '',
        );
        destination = user.role != UserRole.volunteer
            ? RoleTab.home.path
            : id == null || id < 1
            ? personal
                  ? '${RoleTab.tasks.path}?view=mine'
                  : RoleTab.tasks.path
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
      GoRoute(
        path: '/delivery-confirmation',
        name: AppRouteNames.deliveryConfirmation,
        builder: (context, state) => DeliveryConfirmationScannerScreen.general(
          onBack: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.goNamed(RoleTab.home.name);
            }
          },
          onOpenRequest: (id) {
            context.goNamed(
              AppRouteNames.requestDetail,
              pathParameters: {'requestId': '$id'},
            );
          },
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final user = ref.read(authenticatedUserProvider);
          if (user == null) return const SizedBox.shrink();
          final path = switch (state.topRoute?.name) {
            AppRouteNames.requestDetail => RoleTab.requests.path,
            AppRouteNames.volunteerTaskDetail ||
            AppRouteNames.volunteerPersonalTaskDetail ||
            AppRouteNames.pickupQr ||
            AppRouteNames.dropoffQr => RoleTab.tasks.path,
            _ => state.uri.path,
          };
          return RoleShell(
            tabs: RoleTab.forRole(user.role),
            path: path,
            child: child,
          );
        },
        routes: [
          for (final tab in RoleTab.values)
            GoRoute(
              path: tab.path,
              name: tab.name,
              builder: (context, state) => switch (tab) {
                RoleTab.home =>
                  ref.read(authenticatedUserProvider)?.role ==
                          UserRole.attendant
                      ? AttendantHomeScreen(
                          onViewRequests: (shortcut) => context.goNamed(
                            RoleTab.requests.name,
                            queryParameters: {'view': shortcut.name},
                          ),
                          onOpenRequest: (id) => _openRequest(context, id),
                          onScanDelivery: () => context.pushNamed<void>(
                            AppRouteNames.deliveryConfirmation,
                          ),
                        )
                      : VolunteerHomeScreen(
                          onViewAvailable: () =>
                              context.goNamed(RoleTab.tasks.name),
                          onOpenDelivery: (id) =>
                              _openVolunteerDelivery(context, id),
                          onOpenTask: (id) => _openVolunteerTask(context, id),
                        ),
                RoleTab.requests => _requestList(context, state),
                RoleTab.tasks => _taskList(context, state),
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
                if (tab == RoleTab.tasks)
                  GoRoute(
                    parentNavigatorKey: rootNavigator,
                    path: 'mine/:deliveryId',
                    name: AppRouteNames.volunteerPersonalTaskDetail,
                    builder: (context, state) {
                      final id = int.parse(state.pathParameters['deliveryId']!);
                      return VolunteerPersonalTaskDetailScreen(
                        key: ValueKey(id),
                        deliveryId: id,
                        onBack: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            _goToMyTasks(context);
                          }
                        },
                        onLeft: () => _goToMyTasks(context),
                        onPickup: () => _openDeliveryQr(
                          context,
                          AppRouteNames.pickupQr,
                          id,
                        ),
                        onDropoff: () => _openDeliveryQr(
                          context,
                          AppRouteNames.dropoffQr,
                          id,
                        ),
                      );
                    },
                    routes: [
                      GoRoute(
                        parentNavigatorKey: rootNavigator,
                        path: 'pickup-qr',
                        name: AppRouteNames.pickupQr,
                        builder: (context, state) {
                          final id = int.parse(
                            state.pathParameters['deliveryId']!,
                          );
                          return PickupQrScreen(
                            deliveryId: id,
                            onBack: context.pop,
                            onVerified: () => context.pushReplacementNamed(
                              AppRouteNames.dropoffQr,
                              pathParameters: {'deliveryId': '$id'},
                            ),
                          );
                        },
                      ),
                      GoRoute(
                        parentNavigatorKey: rootNavigator,
                        path: 'dropoff-qr',
                        name: AppRouteNames.dropoffQr,
                        builder: (context, state) {
                          final id = int.parse(
                            state.pathParameters['deliveryId']!,
                          );
                          return DropoffQrScreen(
                            key: ValueKey(id),
                            deliveryId: id,
                            onBack: context.pop,
                          );
                        },
                      ),
                    ],
                  ),
                if (tab == RoleTab.tasks)
                  GoRoute(
                    parentNavigatorKey: rootNavigator,
                    path: ':requestId',
                    name: AppRouteNames.volunteerTaskDetail,
                    builder: (context, state) {
                      final id = int.parse(state.pathParameters['requestId']!);
                      return VolunteerTaskDetailScreen(
                        key: ValueKey(id),
                        requestId: id,
                        onBack: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.goNamed(RoleTab.tasks.name);
                          }
                        },
                        onClaimed: () => _goToMyTasks(context),
                      );
                    },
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

Widget _requestList(BuildContext context, GoRouterState state) {
  final shortcut = RequestListShortcut.values
      .where((view) => view.name == state.uri.queryParameters['view'])
      .firstOrNull;
  return RequestListScreen(
    key: ValueKey(shortcut),
    shortcut: shortcut,
    onRequestSelected: (id) => _openRequest(context, id),
  );
}

Widget _taskList(BuildContext context, GoRouterState state) {
  final mine =
      state.uri.queryParameters['view'] == 'mine' ||
      state.uri.path.startsWith('${RoleTab.tasks.path}/mine/');
  return VolunteerTaskListScreen(
    key: ValueKey(mine),
    initialMine: mine,
    onOpenTask: (id) => _openVolunteerTask(context, id),
    onOpenDelivery: (id) => _openVolunteerDelivery(context, id),
  );
}

void _openVolunteerTask(BuildContext context, int id) =>
    context.pushNamed<void>(
      AppRouteNames.volunteerTaskDetail,
      pathParameters: {'requestId': '$id'},
    );

void _openVolunteerDelivery(BuildContext context, int id) =>
    context.pushNamed<void>(
      AppRouteNames.volunteerPersonalTaskDetail,
      pathParameters: {'deliveryId': '$id'},
    );

void _goToMyTasks(BuildContext context) =>
    context.goNamed(RoleTab.tasks.name, queryParameters: {'view': 'mine'});

void _openDeliveryQr(BuildContext context, String route, int id) {
  context.pushNamed<void>(route, pathParameters: {'deliveryId': '$id'});
}

void _openRequest(BuildContext context, int id) {
  context.pushNamed<void>(
    AppRouteNames.requestDetail,
    pathParameters: {'requestId': '$id'},
  );
}
