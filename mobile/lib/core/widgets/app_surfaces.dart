import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class AppContent extends StatelessWidget {
  const AppContent({
    super.key,
    required this.child,
    this.maxWidth = AppSpace.contentWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class AppIconTile extends StatelessWidget {
  const AppIconTile(
    this.icon, {
    super.key,
    this.background = AppPalette.mint,
    this.foreground = AppPalette.emerald,
    this.size = 40,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(AppRadius.field),
    ),
    child: Icon(icon, size: size * 0.55, color: foreground),
  );
}

class AppBrand extends StatelessWidget {
  const AppBrand({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const AppIconTile(
        Icons.volunteer_activism_outlined,
        background: AppPalette.emerald,
        foreground: Colors.white,
      ),
      const SizedBox(width: AppSpace.md),
      Flexible(
        child: Text('YardımAğı', style: Theme.of(context).textTheme.titleLarge),
      ),
    ],
  );
}

class AppStatePanel extends StatelessWidget {
  const AppStatePanel({
    super.key,
    required this.title,
    this.icon,
    this.description,
    this.action,
    this.loading = false,
    this.tone = AppStatusTone.neutral,
  });

  final String title;
  final IconData? icon;
  final String? description;
  final Widget? action;
  final bool loading;
  final AppStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading)
          const SizedBox.square(
            dimension: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        else if (icon case final symbol?)
          AppIconTile(
            symbol,
            background: tone.background,
            foreground: tone.foreground,
          ),
        const SizedBox(height: AppSpace.md),
        Text(title, textAlign: TextAlign.center, style: type.titleMedium),
        if (description case final text?) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            text,
            textAlign: TextAlign.center,
            style: type.bodyMedium?.copyWith(color: AppPalette.muted),
          ),
        ],
        if (action case final button?) ...[
          const SizedBox(height: AppSpace.sm),
          button,
        ],
      ],
    );
  }
}

class AppNotice extends StatelessWidget {
  const AppNotice(
    this.message, {
    super.key,
    required this.icon,
    this.tone = AppStatusTone.neutral,
  });

  final String message;
  final IconData icon;
  final AppStatusTone tone;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: tone.foreground, size: 20),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: tone.foreground),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
