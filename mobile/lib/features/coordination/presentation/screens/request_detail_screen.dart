import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/delivery_address.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import '../delivery_confirmation_controller.dart';
import '../widgets/work_status.dart';
import '../work_providers.dart';
import 'delivery_confirmation_scanner_screen.dart';
import 'delivery_map_screen.dart';

class RequestDetailScreen extends ConsumerWidget {
  const RequestDetailScreen({super.key, required this.requestId});

  final int requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = requestDetailProvider(requestId);
    final result = ref.watch(provider);
    final confirmationProvider = deliveryConfirmationTargetProvider(requestId);
    final access = ref.watch(confirmationProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppPalette.emerald,
        foregroundColor: theme.colorScheme.onPrimary,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Text('Talep #${result.asData?.value?.id ?? requestId}'),
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onPrimary,
        ),
      ),
      body: SafeArea(
        top: false,
        child: AppContent(
          child: RefreshIndicator(
            semanticsLabel: 'Talep detayını yenile',
            onRefresh: () async {
              await ref
                  .refresh(provider.future)
                  .then<void>((_) {}, onError: (Object _, StackTrace _) {});
            },
            child: result.when(
              loading: () => const _DetailList(
                children: [
                  AppStatePanel(title: 'Talep yükleniyor', loading: true),
                ],
              ),
              error: (error, _) => _DetailList(
                children: [_errorPanel(error, () => ref.invalidate(provider))],
              ),
              data: (detail) => detail == null
                  ? const _DetailList(children: [_accessDenied])
                  : _RequestDetails(
                      detail: detail,
                      onConfirm:
                          !access.isLoading && access.asData?.value != null
                          ? () {
                              final current = ref.read(confirmationProvider);
                              final target = current.asData?.value;
                              if (current.isLoading ||
                                  target == null ||
                                  ModalRoute.of(context)?.isCurrent != true) {
                                return;
                              }
                              Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      DeliveryConfirmationScannerScreen(
                                        target: target,
                                      ),
                                ),
                              );
                            }
                          : null,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  static const _accessDenied = AppStatePanel(
    icon: Icons.lock_outline,
    title: 'Bu talebi görüntüleme yetkiniz yok.',
  );

  Widget _errorPanel(Object error, VoidCallback retry) {
    final status = error is DioException ? error.response?.statusCode : null;
    return switch (status) {
      401 => const AppStatePanel(
        icon: Icons.lock_outline,
        title: 'Oturum süreniz doldu. Tekrar giriş yapın.',
      ),
      403 => _accessDenied,
      404 => const AppStatePanel(
        icon: Icons.search_off_rounded,
        title: 'Talep bulunamadı.',
      ),
      _ => AppStatePanel(
        icon: Icons.cloud_off_outlined,
        tone: AppStatusTone.critical,
        title: 'Talep yüklenemedi.',
        description: 'Bağlantınızı kontrol edip tekrar deneyin.',
        action: OutlinedButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Tekrar Dene'),
        ),
      ),
    };
  }
}

class _DetailList extends StatelessWidget {
  const _DetailList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(
      AppSpace.page,
      AppSpace.lg,
      AppSpace.page,
      AppSpace.xl,
    ),
    itemCount: children.length,
    itemBuilder: (context, index) => children[index],
    separatorBuilder: (context, index) => const SizedBox(height: AppSpace.md),
  );
}

class _RequestDetails extends StatelessWidget {
  const _RequestDetails({required this.detail, this.onConfirm});

  final RequestDetail detail;
  final VoidCallback? onConfirm;
  static const _unspecified = 'Belirtilmedi';

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final secondary = type.bodyMedium?.copyWith(color: AppPalette.muted);
    final createdAt = detail.createdAt;
    final point = _mapPoint();
    final people = detail.peopleNumber;
    final pendingAssignment =
        detail.status == RequestStatus.open ||
        detail.status == RequestStatus.matched;
    final distance = detail.matchedDistanceKm;
    return _DetailList(
      children: [
        _DetailCard(
          children: [
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              children: [
                WorkStatusBadge(
                  detail.status?.label ?? 'Durum belirtilmedi',
                  requestStatusTone(detail.status),
                  textStyle: type.labelLarge,
                ),
                WorkStatusBadge(
                  'Aciliyet: ${detail.urgency?.label ?? _unspecified}',
                  urgencyTone(detail.urgency?.code),
                  textStyle: type.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 18,
                  color: AppPalette.muted,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    createdAt == null
                        ? 'Oluşturulma tarihi belirtilmedi'
                        : 'Oluşturulma: ${workDateLabel(createdAt)}',
                    style: secondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        if (onConfirm != null)
          FilledButton.icon(
            onPressed: onConfirm,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Teslimatı Doğrula'),
          ),
        _DetailCard(
          title: 'İhtiyaçlar',
          children: [
            if (detail.items.isEmpty)
              Text('İhtiyaç kalemi belirtilmemiş.', style: secondary),
            for (final (index, item) in detail.items.indexed) ...[
              if (index > 0) const Divider(height: AppSpace.lg),
              _SupplyRow(item: item),
            ],
          ],
        ),
        _DetailCard(
          title: 'Kişi sayısı',
          icon: Icons.people_outline_rounded,
          children: [Text(people == null ? _unspecified : '$people kişi')],
        ),
        _DetailCard(
          title: 'Teslimat konumu',
          children: [
            Text(detail.address ?? 'Adres belirtilmedi.'),
            const SizedBox(height: AppSpace.md),
            if (point == null) ...[
              Text(
                'Bu talep için haritada gösterilebilecek geçerli bir konum yok.',
                style: secondary,
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: point == null
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (context) => DeliveryMapScreen(
                            initialPoint: point,
                            readOnly: true,
                          ),
                        ),
                      ),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Haritada Gör'),
              ),
            ),
          ],
        ),
        _DetailCard(
          title: 'Açıklama',
          children: [
            Text(
              detail.description ?? 'Açıklama eklenmemiş.',
              style: detail.description == null ? secondary : null,
            ),
          ],
        ),
        _DetailCard(
          title: 'İletişim',
          children: [
            _DetailField(
              'Afetzede adı soyadı',
              detail.contactName ?? _unspecified,
            ),
            const SizedBox(height: AppSpace.md),
            _DetailField('Telefon', detail.contactPhone ?? _unspecified),
          ],
        ),
        _DetailCard(
          title: 'Koordinasyon',
          children: [
            _DetailField(
              'Yardım merkezi',
              detail.matchedCenterName ??
                  (detail.status == RequestStatus.open
                      ? 'Eşleşme bekleniyor.'
                      : _unspecified),
              note: detail.matchedCenterName != null && distance != null
                  ? '${distance.toString().replaceAll('.', ',')} km'
                  : null,
            ),
            const SizedBox(height: AppSpace.md),
            _DetailField(
              'Gönüllü',
              detail.volunteerName ??
                  (pendingAssignment ? 'Henüz belirlenmedi.' : _unspecified),
            ),
            const SizedBox(height: AppSpace.md),
            _DetailField(
              'Teslimat durumu',
              detail.deliveryStatus?.label ??
                  (pendingAssignment && detail.volunteerName == null
                      ? 'Henüz başlamadı.'
                      : _unspecified),
            ),
            const SizedBox(height: AppSpace.md),
            _DetailField(
              'Talebi oluşturan görevli',
              detail.createdByName ?? _unspecified,
            ),
            if (detail.cancelReason case final reason?
                when detail.status == RequestStatus.cancelled) ...[
              const Divider(height: AppSpace.xl),
              _DetailField('İptal nedeni', reason),
            ],
          ],
        ),
      ],
    );
  }

  LatLng? _mapPoint() {
    final lat = detail.latitude;
    final lng = detail.longitude;
    if (lat == null || lng == null) return null;
    final point = LatLng(lat, lng);
    return isDeliveryPoint(point) ? point : null;
  }
}

class _SupplyRow extends StatelessWidget {
  const _SupplyRow({required this.item});

  final RequestedSupply item;

  @override
  Widget build(BuildContext context) {
    final icon = switch (item.code) {
      'WATER' => Icons.water_drop_outlined,
      'FOOD' => Icons.restaurant_outlined,
      'BLANKET' => Icons.bed_outlined,
      'HYGIENE' => Icons.soap_outlined,
      'BABY_SUPPLY' => Icons.child_care_outlined,
      'MEDICAL' => Icons.medical_services_outlined,
      'CLOTHING' => Icons.checkroom_outlined,
      'SHELTER' => Icons.cottage_outlined,
      _ => Icons.inventory_2_outlined,
    };
    return Row(
      children: [
        AppIconTile(icon),
        const SizedBox(width: AppSpace.md),
        Expanded(flex: 3, child: Text(item.name)),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          flex: 2,
          child: Text(
            '${item.quantity} ${item.unit ?? ''}'.trimRight(),
            textAlign: TextAlign.end,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({this.title, this.icon, required this.children});

  final String? title;
  final IconData? icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Card(
      shape: AppTheme.cardShape.copyWith(
        borderRadius: BorderRadius.circular(AppRadius.action),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: DefaultTextStyle(
          style: type.bodyLarge!,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title case final heading?) ...[
                Row(
                  children: [
                    if (icon case final symbol?) ...[
                      Icon(symbol, color: AppPalette.emerald),
                      const SizedBox(width: AppSpace.sm),
                    ],
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          heading,
                          style: type.titleLarge?.copyWith(fontSize: 18),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
              ],
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField(this.label, this.value, {this.note});

  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppPalette.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: secondary),
        const SizedBox(height: AppSpace.xs),
        Text(value),
        if (note case final text?) Text(text, style: secondary),
      ],
    );
  }
}
