import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import 'delivery_map_tiles.dart';
import 'work_list_card_parts.dart';

class VolunteerTaskMap extends StatefulWidget {
  const VolunteerTaskMap({super.key, this.pickup, this.dropoff});

  final LatLng? pickup;
  final LatLng? dropoff;

  @override
  State<VolunteerTaskMap> createState() => _VolunteerTaskMapState();
}

class _VolunteerTaskMapState extends State<VolunteerTaskMap> {
  final _controller = MapController();
  var _tileGeneration = 0;
  var _tileError = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickup;
    final dropoff = widget.dropoff;
    final first = pickup ?? dropoff;
    if (first == null) {
      return const AppNotice(
        'Haritada gösterilebilecek konum bulunamadı.',
        icon: Icons.map_outlined,
      );
    }
    final twoPoints = pickup != null && dropoff != null && pickup != dropoff;
    final generation = _tileGeneration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: 2.15,
            child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                backgroundColor: AppPalette.mint,
                initialCenter: first,
                initialZoom: 15,
                initialCameraFit: twoPoints
                    ? CameraFit.coordinates(
                        coordinates: [pickup, dropoff],
                        padding: const EdgeInsets.fromLTRB(38, 46, 38, 44),
                        maxZoom: 16,
                      )
                    : null,
                minZoom: 0,
                maxZoom: 19,
              ),
              children: [
                TileLayer(
                  key: ValueKey(generation),
                  urlTemplate: deliveryTileUrl,
                  userAgentPackageName: deliveryMapUserAgent,
                  maxNativeZoom: 19,
                  panBuffer: 0,
                  errorTileCallback: (_, _, _) {
                    if (!mounted ||
                        _tileError ||
                        generation != _tileGeneration) {
                      return;
                    }
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted &&
                          !_tileError &&
                          generation == _tileGeneration) {
                        setState(() => _tileError = true);
                      }
                    });
                    WidgetsBinding.instance.ensureVisualUpdate();
                  },
                ),
                if (twoPoints)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [pickup, dropoff],
                        color: AppPalette.emerald,
                        strokeWidth: 3,
                        pattern: StrokePattern.dashed(segments: const [8, 5]),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (pickup != null)
                      _marker(
                        pickup,
                        AppPalette.emerald,
                        'Yardım Merkezi',
                        offset: pickup == dropoff ? -0.6 : 0,
                      ),
                    if (dropoff != null)
                      _marker(
                        dropoff,
                        AppPalette.error,
                        'Teslimat Noktası',
                        offset: pickup == dropoff ? 0.6 : 0,
                      ),
                  ],
                ),
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.xs),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _zoomButton('Uzaklaştır', Icons.remove, -1),
                        _zoomButton('Yakınlaştır', Icons.add, 1),
                      ],
                    ),
                  ),
                ),
                const DeliveryMapAttribution(compact: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.xs,
          children: [
            if (pickup != null)
              const WorkListFact(
                icon: Icons.location_on,
                label: 'Yardım Merkezi',
                color: AppPalette.emerald,
              ),
            if (dropoff != null)
              const WorkListFact(
                icon: Icons.location_on,
                label: 'Teslimat Noktası',
                color: AppPalette.error,
              ),
            if (twoPoints)
              const WorkListFact(
                icon: Icons.more_horiz,
                label: 'Kuş uçuşu bağlantı',
                color: AppPalette.muted,
              ),
          ],
        ),
        if (_tileError)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() {
                _tileError = false;
                _tileGeneration++;
              }),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Harita yüklenemedi. Tekrar dene'),
            ),
          ),
      ],
    );
  }

  Marker _marker(
    LatLng point,
    Color color,
    String label, {
    required double offset,
  }) => Marker(
    point: point,
    width: 42,
    height: 42,
    alignment: Alignment(offset, -0.75),
    child: Semantics(
      label: label,
      child: Icon(Icons.location_on_rounded, size: 38, color: color),
    ),
  );

  Widget _zoomButton(String label, IconData icon, double delta) =>
      IconButton.filledTonal(
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: AppPalette.surface,
          foregroundColor: AppPalette.emerald,
        ),
        onPressed: () => _controller.move(
          _controller.camera.center,
          (_controller.camera.zoom + delta).clamp(0.0, 19.0),
        ),
        icon: Icon(icon),
      );
}
