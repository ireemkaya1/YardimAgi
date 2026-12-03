import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../domain/auth_user.dart';
import 'profile_settings_sheet.dart';

class ProfileContent extends StatelessWidget {
  const ProfileContent({super.key, required this.user, required this.onLogout});

  final AuthUser user;
  final VoidCallback? onLogout;

  static const _horizontalInset = 14.0;
  static const _menuIconSize = 36.0;
  static const _menuChevron = Icon(
    Icons.chevron_right_rounded,
    color: AppPalette.ink,
    size: 20,
  );

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return AppContent(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          _horizontalInset,
          AppSpace.xl,
          _horizontalInset,
          AppSpace.xl,
        ),
        children: [
          _ProfileHeader(user: user),
          const SizedBox(height: AppSpace.xl),
          Card(
            color: Colors.white,
            shape: AppTheme.cardShape.copyWith(
              borderRadius: BorderRadius.circular(AppRadius.action),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final option in ProfileOption.values) ...[
                  if (option != ProfileOption.account)
                    const Divider(
                      height: 1,
                      indent: _horizontalInset + _menuIconSize + AppSpace.md,
                      endIndent: _horizontalInset,
                    ),
                  ListTile(
                    minTileHeight: 58,
                    minLeadingWidth: _menuIconSize,
                    horizontalTitleGap: AppSpace.md,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: _horizontalInset,
                    ),
                    leading: Container(
                      width: _menuIconSize,
                      height: _menuIconSize,
                      decoration: BoxDecoration(
                        color: AppPalette.mint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        option.icon,
                        size: 20,
                        color: AppPalette.emerald,
                      ),
                    ),
                    title: Text(
                      option.title,
                      style: type.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: option == ProfileOption.language
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 112),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    profileLanguage,
                                    textAlign: TextAlign.end,
                                    style: type.bodyMedium?.copyWith(
                                      color: AppPalette.muted,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpace.md),
                                _menuChevron,
                              ],
                            ),
                          )
                        : _menuChevron,
                    onTap: () => _showOption(context, option),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.page),
          OutlinedButton.icon(
            onPressed: onLogout,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppPalette.emerald,
              side: const BorderSide(color: AppPalette.emerald),
              minimumSize: const Size(0, 48),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              textStyle: type.titleMedium,
            ),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
  }

  Future<void> _showOption(BuildContext context, ProfileOption option) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: AppSpace.contentWidth),
        builder: (context) => ProfileSettingsSheet(option: option),
      );
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user});

  final AuthUser user;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final center = user.center?.trim();
    return Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppPalette.ink.withValues(alpha: 0.14),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: CircleAvatar(
            radius: 44,
            backgroundColor: Color.lerp(AppPalette.mint, Colors.white, 0.45),
            foregroundColor: Color.lerp(AppPalette.emerald, Colors.white, 0.22),
            child: const Icon(Icons.person_rounded, size: 56),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Semantics(
          header: true,
          child: Text(
            user.name,
            textAlign: TextAlign.center,
            style: type.titleLarge,
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppPalette.mint,
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.field)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm,
              vertical: 5,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 16,
                  color: AppPalette.emerald,
                ),
                const SizedBox(width: AppSpace.xs),
                Flexible(
                  child: Text(
                    user.role.label,
                    textAlign: TextAlign.center,
                    style: type.labelLarge?.copyWith(color: AppPalette.emerald),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (center != null && center.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.account_balance_outlined,
                size: 18,
                color: AppPalette.ink,
              ),
              const SizedBox(width: AppSpace.sm),
              Flexible(
                child: Text(
                  center,
                  textAlign: TextAlign.center,
                  style: type.bodyMedium,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
