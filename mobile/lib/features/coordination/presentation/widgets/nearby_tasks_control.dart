import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../nearby_tasks_controller.dart';

class NearbyTasksControl extends StatelessWidget {
  const NearbyTasksControl({
    super.key,
    required this.state,
    required this.onEnabledChanged,
    required this.onRadiusChanged,
    required this.onRefresh,
    required this.onSettings,
    required this.onRetryCenters,
    this.centersLoading = false,
    this.centersFailed = false,
    this.unresolved = 0,
    this.needsLocationForSorting = false,
  });

  final NearbyTasksState state;
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<int> onRadiusChanged;
  final VoidCallback onRefresh;
  final Future<bool> Function() onSettings;
  final VoidCallback onRetryCenters;
  final bool centersLoading;
  final bool centersFailed;
  final int unresolved;
  final bool needsLocationForSorting;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final secondary = type.bodySmall?.copyWith(color: AppPalette.muted);
    final problem = state.problem;
    final status = state.loading
        ? 'Konum alınıyor…'
        : problem != null
        ? 'Konum alınamadı'
        : state.point != null
        ? 'Konum alındı'
        : 'Konum bekleniyor';

    return Card(
      color: AppPalette.softMint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsetsDirectional.fromSTEB(
              AppSpace.md,
              0,
              AppSpace.sm,
              0,
            ),
            dense: true,
            secondary: const Icon(
              Icons.my_location_rounded,
              color: AppPalette.emerald,
            ),
            title: Text('Yakınımdaki Görevler', style: type.titleSmall),
            subtitle: Text(
              state.enabled ? status : 'Mesafe filtresi kapalı',
              style: secondary,
            ),
            value: state.enabled,
            onChanged: onEnabledChanged,
          ),
          if (state.enabled || centersFailed || needsLocationForSorting)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                0,
                AppSpace.md,
                AppSpace.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.xs,
                children: [
                  if (state.enabled) ...[
                    Text(
                      'Mesafe, paketi alacağınız yardım merkezine göre kuş uçuşu hesaplanır.',
                      style: secondary,
                    ),
                    Wrap(
                      spacing: AppSpace.sm,
                      children: [
                        for (final radius in nearbyTaskRadiiKm)
                          ChoiceChip(
                            label: Text('$radius km'),
                            selected: state.radiusKm == radius,
                            selectedColor: AppPalette.mint,
                            onSelected: (_) => onRadiusChanged(radius),
                          ),
                      ],
                    ),
                    if (problem != null)
                      Text(
                        '${problem.message} Uygun görevleri görüntülemeye devam edebilirsiniz.',
                        style: secondary,
                      ),
                    Wrap(
                      spacing: AppSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: state.loading ? null : onRefresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(
                            problem == null
                                ? 'Konumu yenile'
                                : 'Konumu tekrar dene',
                          ),
                        ),
                        if (problem?.hasSettings == true)
                          TextButton(
                            onPressed: () async {
                              if (!await onSettings() && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Ayarlar açılamadı. Cihazınızın Ayarlar uygulamasını kullanın.',
                                    ),
                                  ),
                                );
                              }
                            },
                            child: Text(
                              problem == NearbyLocationProblem.servicesDisabled
                                  ? 'Konum ayarları'
                                  : 'Uygulama ayarları',
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (centersLoading && state.enabled)
                    Text(
                      'Yardım merkezi konumları yükleniyor…',
                      style: secondary,
                    ),
                  if (centersFailed) ...[
                    Text(
                      'Yardım merkezi konumları yüklenemedi. Yakınlık filtresi uygulanmadı.',
                      style: secondary,
                    ),
                    TextButton(
                      onPressed: onRetryCenters,
                      child: const Text('Merkezleri tekrar yükle'),
                    ),
                  ],
                  if (unresolved > 0)
                    Text(
                      '$unresolved görevin yardım merkezi konumu doğrulanamadığı için bu sonuçlara eklenmedi.',
                      style: secondary,
                    ),
                  if (needsLocationForSorting && !state.enabled)
                    Text(
                      'Yakınlığa göre sıralamak için Yakınımdaki Görevler’i açıp konum alın.',
                      style: secondary,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
