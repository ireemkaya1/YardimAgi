import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/delivery_address.dart';
import '../../data/delivery_token_inspection.dart';
import '../widgets/delivery_qr_page.dart';
import 'delivery_map_screen.dart';

class DeliveryInspectionPreview extends StatelessWidget {
  const DeliveryInspectionPreview({
    super.key,
    required this.inspection,
    required this.onConfirm,
    required this.onCancel,
  });

  final DeliveryTokenInspection inspection;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final latitude = inspection.latitude;
    final longitude = inspection.longitude;
    final point = latitude != null && longitude != null
        ? LatLng(latitude, longitude)
        : null;
    return DeliveryQrPage(
      title: 'Teslimat Önizlemesi',
      onBack: onCancel,
      bottomAction: FilledButton(
        onPressed: onConfirm,
        child: const Text('Teslimatı Onayla'),
      ),
      children: [
        const AppNotice(
          'Teslimat adresini ve malzemeleri kontrol edin. Onay verdiğinizde teslimat kaydedilir.',
          icon: Icons.fact_check_outlined,
          tone: AppStatusTone.info,
        ),
        _PreviewCard(
          title: 'Teslimat Bilgileri',
          children: [
            _Field('Teslimat numarası', '#${inspection.deliveryId}'),
            _Field('Talep numarası', '#${inspection.requestId}'),
            _Field('Yardım merkezi', inspection.centerName),
            _Field('Gönüllü', inspection.volunteerName),
            _Field('Teslimat adresi', inspection.address),
            if (point != null && isDeliveryPoint(point))
              OutlinedButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: const Text('Haritada Gör'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => DeliveryMapScreen(
                      initialPoint: point,
                      readOnly: true,
                      readOnlyTitle: 'Teslimat Noktası',
                    ),
                  ),
                ),
              ),
          ],
        ),
        _PreviewCard(
          title: 'Teslim Edilecek Malzemeler',
          children: [
            if (inspection.items.isEmpty)
              const Text('Malzeme bilgisi bulunamadı.'),
            for (final item in inspection.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppPalette.emerald,
                ),
                title: Text(item.name),
                subtitle: Text(
                  '${item.quantity}${item.unit == null ? '' : ' ${item.unit}'}',
                ),
              ),
            const Divider(),
            _Field('Toplam birim', inspection.totalUnits?.toString()),
          ],
        ),
        OutlinedButton(onPressed: onCancel, child: const Text('Vazgeç')),
      ],
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.sm,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ...children,
        ],
      ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: AppPalette.muted),
      ),
      Text(value ?? 'Belirtilmedi'),
    ],
  );
}
