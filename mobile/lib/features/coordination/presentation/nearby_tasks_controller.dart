import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart'
    show LocationServiceDisabledException, PermissionDeniedException;
import 'package:latlong2/latlong.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/delivery_locations.dart';
import '../data/nearby_task_distances.dart';
import 'work_providers.dart';

const nearbyTaskRadiiKm = [10, 25, 50, 100];
const defaultNearbyRadiusKm = 25;

enum NearbyLocationProblem {
  denied(
    'Konum izni verilmedi. Tekrar deneyebilir veya uygulama ayarlarından izin verebilirsiniz.',
  ),
  deniedForever('Konum izni kapalı. Uygulama ayarlarından konum iznini açın.'),
  servicesDisabled(
    'Konum hizmetleri kapalı. Konum ayarlarından açıp tekrar deneyin.',
  ),
  timeout('Konum alınırken zaman aşımı oldu. Tekrar deneyin.'),
  unavailable('Geçerli bir cihaz konumu alınamadı. Tekrar deneyin.');

  const NearbyLocationProblem(this.message);
  final String message;

  bool get hasSettings =>
      this == denied || this == deniedForever || this == servicesDisabled;

  static NearbyLocationProblem fromError(Object error) => switch (error) {
    LocationIssue(kind: LocationIssueKind.denied) ||
    PermissionDeniedException() => denied,
    LocationIssue(kind: LocationIssueKind.deniedForever) => deniedForever,
    LocationIssue(kind: LocationIssueKind.servicesDisabled) ||
    LocationServiceDisabledException() => servicesDisabled,
    TimeoutException() => timeout,
    _ => unavailable,
  };
}

class NearbyTasksState {
  const NearbyTasksState({
    this.enabled = false,
    this.radiusKm = defaultNearbyRadiusKm,
    this.point,
    this.loading = false,
    this.problem,
  });

  final bool enabled;
  final int radiusKm;
  final LatLng? point;
  final bool loading;
  final NearbyLocationProblem? problem;
}

final nearbyTasksProvider =
    NotifierProvider<NearbyTasksController, NearbyTasksState>(
      NearbyTasksController.new,
    );

final nearbyCenterDistancesProvider =
    Provider.autoDispose<AsyncValue<Map<int, double>>?>((ref) {
      final point = ref.watch(
        nearbyTasksProvider.select((state) => state.point),
      );
      if (point == null) return null;
      return ref
          .watch(volunteerCentersProvider)
          .whenData(
            (centers) => volunteerCenterDistances(point, centers.values),
          );
    });

class NearbyTasksController extends Notifier<NearbyTasksState> {
  int _generation = 0;
  Future<void>? _inFlight;

  @override
  NearbyTasksState build() {
    ref.watch(
      authControllerProvider.select(
        (auth) => auth.status == AuthStatus.authenticated ? auth.user : null,
      ),
    );
    _generation++;
    return const NearbyTasksState();
  }

  Future<void> setEnabled(bool enabled) async {
    if (state.enabled == enabled || _volunteer == null) return;
    _generation++;
    state = NearbyTasksState(
      enabled: enabled,
      radiusKm: state.radiusKm,
      point: state.point,
    );
    if (enabled && state.point == null) await refresh();
  }

  void setRadius(int km) {
    if (!state.enabled || !nearbyTaskRadiiKm.contains(km)) return;
    state = NearbyTasksState(
      enabled: true,
      radiusKm: km,
      point: state.point,
      loading: state.loading,
      problem: state.problem,
    );
  }

  void resetFilter() {
    _generation++;
    state = NearbyTasksState(point: state.point);
  }

  Future<void> refresh() async {
    final user = _volunteer;
    if (!state.enabled || state.loading || user == null) return;
    final generation = ++_generation;
    state = NearbyTasksState(
      enabled: true,
      radiusKm: state.radiusKm,
      point: state.point,
      loading: true,
    );

    // A platform permission prompt or GPS read may still be finishing after a reset.
    // Wait for it before starting a new read and never use its result for the new session.
    final previous = _inFlight;
    if (previous != null) await previous;
    if (!_current(generation, user)) return;

    final acquisition = _acquire(ref.read(deliveryLocationsProvider));
    final pending = acquisition.then<void>((_) {});
    _inFlight = pending;
    final (point, problem) = await acquisition;
    if (identical(_inFlight, pending)) _inFlight = null;
    if (!_current(generation, user)) return;
    state = NearbyTasksState(
      enabled: true,
      radiusKm: state.radiusKm,
      point: point,
      problem: problem,
    );
  }

  Future<bool> openSettings() async {
    if (_volunteer == null || state.problem?.hasSettings != true) return false;
    final service = ref.read(deliveryLocationsProvider);
    try {
      return await (state.problem == NearbyLocationProblem.servicesDisabled
          ? service.openLocationSettings()
          : service.openAppSettings());
    } catch (_) {
      return false;
    }
  }

  Future<(LatLng?, NearbyLocationProblem?)> _acquire(
    DeliveryLocations service,
  ) async {
    try {
      final point = await service.currentPoint();
      return isDeliveryPoint(point)
          ? (point, null)
          : (null, NearbyLocationProblem.unavailable);
    } catch (error) {
      return (null, NearbyLocationProblem.fromError(error));
    }
  }

  AuthUser? get _volunteer {
    final auth = ref.read(authControllerProvider);
    return auth.status == AuthStatus.authenticated &&
            auth.user?.role == UserRole.volunteer
        ? auth.user
        : null;
  }

  bool _current(int generation, AuthUser user) =>
      ref.mounted && generation == _generation && identical(_volunteer, user);
}
