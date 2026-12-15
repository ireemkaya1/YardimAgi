import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/delivery_locations.dart';
import '../widgets/delivery_map_tiles.dart';

class DeliveryMapScreen extends StatefulWidget {
  const DeliveryMapScreen({
    super.key,
    this.initialPoint,
    this.candidates = const [],
    this.readOnly = false,
    this.readOnlyTitle = 'Onaylanan Teslimat Noktası',
  });

  final LatLng? initialPoint;
  final List<LatLng> candidates;
  final bool readOnly;
  final String readOnlyTitle;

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
      _resetTiles();
    });
    _controller.move(point, 16);
  }

  void _resetTiles() {
    _tileReady = false;
    _tileError = false;
    _tileGeneration++;
  }

  void _tileResult(
    int generation, {
    required bool pinTile,
    bool failed = false,
  }) {
    if (!mounted || _tileGeneration != generation) return;
    if (!pinTile && !failed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tileGeneration != generation) return;
      final ready = pinTile ? !failed : _tileReady;
      final error = failed || _tileError;
      if (ready == _tileReady && error == _tileError) return;
      setState(() {
        _tileReady = ready;
        _tileError = error;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    final colors = Theme.of(context).colorScheme;
    final canConfirm = pin != null && _zoom >= 15 && _tileReady;
    final generation = _tileGeneration;
    final tileZoom = _zoom.round();
    final pinOffset = pin == null || widget.readOnly
        ? null
        : const Epsg3857().latLngToOffset(pin, tileZoom.toDouble());
    bool isPinTile(TileCoordinates coords) =>
        pinOffset != null &&
        coords.z == tileZoom &&
        coords.x == (pinOffset.dx / 256).floor() &&
        coords.y == (pinOffset.dy / 256).floor();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.readOnly ? widget.readOnlyTitle : 'Teslimat Noktasını Seç',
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
                            if (!widget.readOnly) _resetTiles();
                          });
                        }
                      },
                      onTap: widget.readOnly
                          ? null
                          : (_, point) {
                              if (isDeliveryPoint(point) && _pin != point) {
                                setState(() {
                                  _pin = point;
                                  _resetTiles();
                                });
                              }
                            },
                    ),
                    children: [
                      TileLayer(
                        // A layer owns callbacks for exactly one pin/zoom generation.
                        key: ValueKey(generation),
                        urlTemplate: deliveryTileUrl,
                        userAgentPackageName: deliveryMapUserAgent,
                        panBuffer: 0,
                        maxNativeZoom: 19,
                        tileBuilder: (context, tileWidget, tile) {
                          if (tile.imageInfo != null && !tile.loadError) {
                            _tileResult(
                              generation,
                              pinTile: isPinTile(tile.coordinates),
                            );
                          }
                          return tileWidget;
                        },
                        errorTileCallback: (tile, _, _) {
                          if (widget.readOnly ||
                              tile.coordinates.z == tileZoom) {
                            _tileResult(
                              generation,
                              pinTile: isPinTile(tile.coordinates),
                              failed: true,
                            );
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
                      const DeliveryMapAttribution(),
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
                    onPressed: () => setState(_resetTiles),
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
