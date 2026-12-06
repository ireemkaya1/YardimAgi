import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/delivery_address.dart';
import '../../data/nearby_task_distances.dart';
import '../../data/volunteer_task.dart';
import '../request_list_filters.dart' show requestListId;
import 'volunteer_task_map.dart';
import 'work_list_card_parts.dart';
import 'work_status.dart';

class VolunteerTaskDetails extends StatelessWidget {
  const VolunteerTaskDetails({
    super.key,
    required this.task,
    this.center,
    this.volunteerDistanceKm,
    this.centerLoading = false,
    this.centerUnavailable = false,
    this.onRetryCenter,
    this.claimNotice,
  });

  final VolunteerTask task;
  final VolunteerPickupCenter? center;
  final double? volunteerDistanceKm;
  final bool centerLoading;
  final bool centerUnavailable;
  final VoidCallback? onRetryCenter;
  final Widget? claimNotice;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final urgency = task.urgency;
    final address = _text(task.address) ?? 'Adres belirtilmemiş';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          children: [
            Semantics(
              header: true,
              child: Text(
                requestListId(task.requestId),
                style: type.headlineMedium,
              ),
            ),
            if (urgency != null)
              WorkListPill(
                urgency.label,
                urgencyTone(urgency.code),
                semanticLabel: 'Aciliyet: ${urgency.label}',
              ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        Text(address, style: type.titleMedium),
        const SizedBox(height: AppSpace.xs),
        WorkListFact(
          icon: Icons.people_outline_rounded,
          label: task.peopleNumber == null
              ? 'Kişi sayısı belirtilmemiş'
              : '${task.peopleNumber} kişi',
          color: AppPalette.muted,
        ),
        if (claimNotice case final notice?) ...[
          const SizedBox(height: AppSpace.md),
          notice,
        ],
        const SizedBox(height: AppSpace.lg),
        VolunteerTaskLocation(
          task: task,
          center: center,
          volunteerDistanceKm: volunteerDistanceKm,
          centerLoading: centerLoading,
          centerUnavailable: centerUnavailable,
          onRetryCenter: onRetryCenter,
        ),
        const SizedBox(height: AppSpace.lg),
        VolunteerTaskSupplies(task: task),
      ],
    );
  }
}

class VolunteerTaskLocation extends StatelessWidget {
  const VolunteerTaskLocation({
    super.key,
    required this.task,
    this.center,
    this.volunteerDistanceKm,
    this.centerLoading = false,
    this.centerUnavailable = false,
    this.onRetryCenter,
  });

  final VolunteerTask task;
  final VolunteerPickupCenter? center;
  final double? volunteerDistanceKm;
  final bool centerLoading;
  final bool centerUnavailable;
  final VoidCallback? onRetryCenter;

  @override
  Widget build(BuildContext context) {
    final address = _text(task.address) ?? 'Adres belirtilmemiş';
    final centerName =
        _text(center?.name) ??
        _text(task.centerName) ??
        'Merkez bilgisi bulunamadı';
    final centerAddress = _text(center?.address);
    final pickup = _mapPoint(center?.latitude, center?.longitude);
    final dropoff = _mapPoint(task.latitude, task.longitude);
    final personal = task.deliveryId != null;
    final distance = switch ((personal, pickup, dropoff)) {
      (false, _, _) => task.distanceKm,
      (true, final from?, final to?) => haversineKm(from, to),
      _ => null,
    };
    final validDistance =
        distance != null && distance.isFinite && distance >= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: AppPalette.softMint,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _LocationFact(
                  icon: Icons.account_balance_outlined,
                  title: 'Yardım Merkezi',
                  value: centerName,
                ),
                const SizedBox(height: AppSpace.sm),
                _LocationFact(
                  icon: Icons.warehouse_outlined,
                  title: 'Merkez Adresi',
                  value:
                      centerAddress ??
                      (centerLoading
                          ? 'Merkez adresi yükleniyor…'
                          : 'Merkez adresi bulunamadı.'),
                ),
                const SizedBox(height: AppSpace.sm),
                _LocationFact(
                  icon: Icons.location_on_outlined,
                  title: 'Teslimat Adresi',
                  value: address,
                ),
                if (!personal || validDistance) ...[
                  const SizedBox(height: AppSpace.sm),
                  _LocationFact(
                    icon: Icons.straighten_rounded,
                    title: 'Merkez–Teslimat Mesafesi',
                    value: validDistance
                        ? '${workDistanceLabel(distance)}\u00a0km · Kuş uçuşu'
                        : 'Mesafe belirtilmemiş.',
                  ),
                ],
                if (volunteerDistanceKm case final nearbyDistance?) ...[
                  const SizedBox(height: AppSpace.sm),
                  _LocationFact(
                    icon: Icons.my_location_rounded,
                    title: 'Merkeze uzaklığın',
                    value:
                        '${workDistanceLabel(nearbyDistance, fractionDigits: 1)}\u00a0km · Kuş uçuşu',
                  ),
                ],
                if (centerUnavailable && onRetryCenter != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: onRetryCenter,
                      child: const Text('Merkez bilgilerini tekrar yükle'),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        VolunteerTaskMap(
          key: ValueKey((pickup, dropoff)),
          pickup: pickup,
          dropoff: dropoff,
        ),
        if (pickup == null && dropoff != null && !centerLoading)
          _mapNote(context, 'Yardım merkezi konumu haritada gösterilemiyor.'),
        if (pickup != null && dropoff == null)
          _mapNote(context, 'Teslimat noktası haritada gösterilemiyor.'),
      ],
    );
  }

  Widget _mapNote(BuildContext context, String message) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.xs),
    child: Text(
      message,
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: AppPalette.muted),
    ),
  );
}

class VolunteerTaskSupplies extends StatelessWidget {
  const VolunteerTaskSupplies({super.key, required this.task});

  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Yardım İhtiyaçları', style: type.titleLarge),
        ),
        const SizedBox(height: AppSpace.sm),
        Card(
          color: AppPalette.softMint,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (task.supplies.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpace.md),
                    child: Text('Yardım kalemi belirtilmemiş.'),
                  ),
                for (final (index, item) in task.supplies.indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
                    child: Row(
                      children: [
                        Icon(
                          workCategoryIcon(item.code),
                          color: AppPalette.emerald,
                          size: 24,
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Text(item.name, style: type.titleSmall),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Flexible(
                          child: Text(
                            '${item.quantity} ${item.unit ?? ''}'.trimRight(),
                            textAlign: TextAlign.end,
                            style: type.labelLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String? _text(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();

LatLng? _mapPoint(num? latitude, num? longitude) {
  if (latitude == null || longitude == null) return null;
  final point = LatLng(latitude.toDouble(), longitude.toDouble());
  return isDeliveryPoint(point) ? point : null;
}

class _LocationFact extends StatelessWidget {
  const _LocationFact({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 24, color: AppPalette.emerald),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: type.titleSmall),
              Text(value, style: type.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}
