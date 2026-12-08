import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';

class DeliveryQrPage extends StatelessWidget {
  const DeliveryQrPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.children,
    this.onRefresh,
  });

  final String title;
  final VoidCallback? onBack;
  final List<Widget> children;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.canvas,
    appBar: AppBar(
      backgroundColor: Colors.white,
      foregroundColor: AppPalette.emerald,
      titleTextStyle: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(color: AppPalette.emerald),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      leading: IconButton(
        onPressed: onBack,
        tooltip: 'Geri',
        icon: const BackButtonIcon(),
      ),
      title: Text(title),
      actions: [
        if (onRefresh != null)
          IconButton(
            onPressed: onRefresh,
            tooltip: 'Teslimat durumunu yenile',
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: AppContent(
        maxWidth: 480,
        child: ListView.separated(
          padding: const EdgeInsets.all(AppSpace.lg),
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpace.lg),
          itemBuilder: (_, index) => children[index],
        ),
      ),
    ),
  );
}
