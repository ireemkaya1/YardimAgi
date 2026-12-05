import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';

const deliveryTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const deliveryMapUserAgent = 'com.yardimagi.yardim_agi';

class DeliveryMapAttribution extends StatelessWidget {
  const DeliveryMapAttribution({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(AppRadius.field),
      ),
      child: TextButton(
        style: compact
            ? TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                textStyle: Theme.of(context).textTheme.labelSmall,
              )
            : null,
        onPressed: () =>
            launchUrl(Uri.https('www.openstreetmap.org', '/copyright')),
        child: const Text('© OpenStreetMap contributors'),
      ),
    ),
  );
}
