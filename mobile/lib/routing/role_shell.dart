import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/domain/auth_user.dart';

enum RoleTab {
  home('/home', 'Ana Sayfa', Icons.home_outlined, Icons.home),
  requests('/requests', 'Talepler', Icons.list_alt_outlined, Icons.list_alt),
  newRequest(
    '/new-request',
    'Yeni Talep',
    Icons.add_circle_outline,
    Icons.add_circle,
  ),
  tasks('/tasks', 'Görevler', Icons.assignment_outlined, Icons.assignment),
  profile('/profile', 'Profil', Icons.person_outline, Icons.person);

  const RoleTab(this.path, this.label, this.icon, this.selectedIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  static List<RoleTab> forRole(UserRole role) => switch (role) {
    UserRole.attendant => [home, requests, newRequest, profile],
    UserRole.volunteer => [home, tasks, profile],
    UserRole.admin => [],
  };
}

class RoleShell extends StatelessWidget {
  const RoleShell({
    super.key,
    required this.tabs,
    required this.path,
    required this.child,
    this.statusBarBackground,
  });

  final List<RoleTab> tabs;
  final String path;
  final Widget child;
  final Color? statusBarBackground;

  @override
  Widget build(BuildContext context) {
    final index = tabs.indexWhere((tab) => tab.path == path);
    if (index < 0) return const SizedBox.shrink();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: statusBarBackground == null
            ? Brightness.dark
            : Brightness.light,
        statusBarBrightness: statusBarBackground == null
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        body: ColoredBox(
          color: statusBarBackground ?? Colors.transparent,
          child: SafeArea(bottom: false, child: child),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(height: 1),
            NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (index) => context.go(tabs[index].path),
              destinations: [
                for (final tab in tabs)
                  NavigationDestination(
                    icon: Icon(tab.icon),
                    selectedIcon: Icon(tab.selectedIcon),
                    label: tab.label,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
