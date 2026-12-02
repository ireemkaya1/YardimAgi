import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/delivery_locations.dart';

class DeliveryMapScreen extends StatefulWidget {
  const DeliveryMapScreen({
    super.key,
    this.initialPoint,
    this.candidates = const [],
    this.readOnly = false,
  });

  final LatLng? initialPoint;
  final List<LatLng> candidates;
  final bool readOnly;

  @override
  State<DeliveryMapScreen> createState() => _DeliveryMapScreenState();
}

class _DeliveryMapScreenState extends State<DeliveryMapScreen> {
  static const _turkiye = LatLng(39, 35);
  final _controller = MapController();
  late LatLng? _pin =
      widget.initialPoint ??
      (widget.candidates.isEmpty ? null : widget.candidates.first);
  int _candidate = 0;
  bool _tileError = false;
  bool _tileReady = false;
  int _tileGeneration = 0;
  late double _zoom = _pin == null ? 5.6 : 16;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _switchCandidate(int index) {
    final point = widget.candidates[index];
    setState(() {
      _candidate = index;
      _pin = point;
      _tileReady = false;
    });
    _controller.move(point, 16);
  }

  void _tileAvailable(int generation, LatLng point, int zoom) {
    if (_tileReady) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !_tileReady &&
          _pin == point &&
          _zoom.round() == zoom &&
          _tileGeneration == generation) {
        setState(() => _tileReady = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    final colors = Theme.of(context).colorScheme;
    final canConfirm = pin != null && _zoom >= 15 && _tileReady && !_tileError;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.readOnly
              ? 'Onaylanan Teslimat Noktası'
              : 'Teslimat Noktasını Seç',
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.readOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.xs,
                  AppSpace.lg,
                  AppSpace.sm,
                ),
                child: AppNotice(
                  widget.candidates.isEmpty
                      ? 'Yakınlaştırın ve teslimat noktasına dokunarak işareti yerleştirin.'
                      : 'Adres sonucu yaklaşık olabilir. İşareti kontrol edin ve gerekirse doğru noktaya dokunun.',
                  icon: Icons.pin_drop_outlined,
                  tone: AppStatusTone.positive,
                ),
              ),
            if (widget.candidates.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Önceki adres sonucu',
                    onPressed: _candidate == 0
                        ? null
                        : () => _switchCandidate(_candidate - 1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Flexible(
                    child: Text(
                      'Adres sonucu ${_candidate + 1} / ${widget.candidates.length}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sonraki adres sonucu',
                    onPressed: _candidate + 1 == widget.candidates.length
                        ? null
                        : () => _switchCandidate(_candidate + 1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.xs,
                  AppSpace.lg,
                  AppSpace.sm,
                ),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: FlutterMap(
                    mapController: _controller,
                    options: MapOptions(
                      backgroundColor: AppPalette.mint,
                      initialCenter:
                          widget.initialPoint ??
                          (widget.candidates.firstOrNull ?? _turkiye),
                      initialZoom: _pin == null ? 5.6 : 16,
                      minZoom: 3,
                      maxZoom: 19,
                      onPositionChanged: (camera, _) {
                        if (_zoom.round() != camera.zoom.round() ||
                            (_zoom >= 15) != (camera.zoom >= 15)) {
                          setState(() {
                            _zoom = camera.zoom;
                            _tileReady = false;
                          });
                        }
                      },
                      onTap: widget.readOnly
                          ? null
                          : (_, point) {
                              if (isDeliveryPoint(point)) {
                                setState(() {
                                  _pin = point;
                                  _tileReady = false;
                                });
                              }
                            },
                    ),
                    children: [
                      TileLayer(
                        key: ValueKey(_tileGeneration),
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.yardimagi.yardim_agi',
                        panBuffer: 0,
                        maxNativeZoom: 19,
                        tileBuilder: (context, tileWidget, tile) {
                          if (pin != null &&
                              tile.imageInfo != null &&
                              !tile.loadError &&
                              tile.coordinates.z == _zoom.round()) {
                            final offset = const Epsg3857().latLngToOffset(
                              pin,
                              tile.coordinates.z.toDouble(),
                            );
                            if ((offset.dx / 256).floor() ==
                                    tile.coordinates.x &&
                                (offset.dy / 256).floor() ==
                                    tile.coordinates.y) {
                              _tileAvailable(
                                _tileGeneration,
                                pin,
                                tile.coordinates.z,
                              );
                            }
                          }
                          return tileWidget;
                        },
                        errorTileCallback: (_, _, _) {
                          if (mounted && !_tileError) {
                            setState(() => _tileError = true);
                          }
                        },
                      ),
                      if (pin != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: pin,
                              width: 44,
                              height: 44,
                              alignment: Alignment.topCenter,
                              child: Icon(
                                Icons.location_on,
                                size: 42,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.sm),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton.filledTonal(
                                style: IconButton.styleFrom(
                                  backgroundColor: AppPalette.surface,
                                  foregroundColor: AppPalette.emerald,
                                  shape: AppTheme.actionShape,
                                ),
                                tooltip: 'Yakınlaştır',
                                onPressed: () => _controller.move(
                                  _controller.camera.center,
                                  (_controller.camera.zoom + 1).clamp(
                                    3.0,
                                    19.0,
                                  ),
                                ),
                                icon: const Icon(Icons.add),
                              ),
                              const SizedBox(height: AppSpace.xs),
                              IconButton.filledTonal(
                                style: IconButton.styleFrom(
                                  backgroundColor: AppPalette.surface,
                                  foregroundColor: AppPalette.emerald,
                                  shape: AppTheme.actionShape,
                                ),
                                tooltip: 'Uzaklaştır',
                                onPressed: () => _controller.move(
                                  _controller.camera.center,
                                  (_controller.camera.zoom - 1).clamp(
                                    3.0,
                                    19.0,
                                  ),
                                ),
                                icon: const Icon(Icons.remove),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Material(
                          color: colors.surface,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(AppRadius.field),
                          ),
                          child: TextButton(
                            onPressed: () => launchUrl(
                              Uri.https('www.openstreetmap.org', '/copyright'),
                            ),
                            child: const Text('© OpenStreetMap contributors'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_tileError)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                child: AppContent(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _tileError = false;
                      _tileReady = false;
                      _tileGeneration++;
                    }),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Harita yüklenemedi. Tekrar dene'),
                  ),
                ),
              ),
            if (!widget.readOnly && !_tileError && pin != null && _zoom < 15)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpace.lg),
                child: Text(
                  'Noktayı doğrulamak için biraz daha yakınlaştırın.',
                ),
              ),
            if (!widget.readOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.sm,
                  AppSpace.lg,
                  AppSpace.md,
                ),
                child: AppContent(
                  child: FilledButton(
                    onPressed: canConfirm
                        ? () => Navigator.of(context).pop(pin)
                        : null,
                    child: const Text('Bu Noktayı Onayla'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
