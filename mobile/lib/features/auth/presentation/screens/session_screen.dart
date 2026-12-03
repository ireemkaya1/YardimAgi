import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../domain/auth_user.dart';
import '../auth_controller.dart';
import '../widgets/profile_content.dart';

class SessionScreen extends ConsumerWidget {
  const SessionScreen({super.key, this.admin = false});

  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    final user = state.user;
    if (user == null) {
      return const Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(AppSpace.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppBrand(),
                  SizedBox(height: AppSpace.section),
                  AppStatePanel(title: 'Oturum doğrulanıyor', loading: true),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final onLogout = state.status == AuthStatus.authenticated
        ? ref.read(authControllerProvider.notifier).logout
        : null;
    if (!admin &&
        (user.role == UserRole.attendant || user.role == UserRole.volunteer)) {
      return ProfileContent(user: user, onLogout: onLogout);
    }

    final type = Theme.of(context).textTheme;
    final content = AppContent(
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.page,
          admin ? AppSpace.page : AppSpace.lg,
          AppSpace.page,
          AppSpace.page,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpace.page),
            decoration: BoxDecoration(
              color: AppPalette.mint,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Row(
              children: [
                AppIconTile(
                  admin
                      ? Icons.admin_panel_settings_outlined
                      : Icons.person_outline_rounded,
                  background: AppPalette.surface,
                  size: 48,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name, style: type.headlineSmall),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        'Rol: ${user.role.label}',
                        style: type.bodyMedium?.copyWith(
                          color: AppPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.page),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Text('Hesap bilgileri', style: type.titleMedium),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.mail_outline_rounded,
                    color: AppPalette.muted,
                  ),
                  title: const Text('E-posta'),
                  subtitle: Text(user.email),
                ),
                if (user.center case final center?) ...[
                  const Divider(
                    height: 1,
                    indent: AppSpace.lg,
                    endIndent: AppSpace.lg,
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.apartment_outlined,
                      color: AppPalette.muted,
                    ),
                    title: Text('Merkez: $center'),
                  ),
                ],
              ],
            ),
          ),
          if (admin) ...[
            const SizedBox(height: AppSpace.lg),
            const AppNotice(
              'Yönetim işlemlerini web panelinden yapabilirsiniz.',
              icon: Icons.language_rounded,
              tone: AppStatusTone.info,
            ),
          ],
          const SizedBox(height: AppSpace.xl),
          OutlinedButton.icon(
            onPressed: onLogout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
    if (!admin) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Yönetici hesabı')),
      body: SafeArea(child: content),
    );
  }
}
