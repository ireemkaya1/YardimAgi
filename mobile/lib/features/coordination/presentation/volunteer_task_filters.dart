import '../data/request_creation.dart';
import '../data/volunteer_task.dart';
import '../data/work_repository.dart';
import 'request_list_filters.dart' show foldWorkSearch;

enum VolunteerTaskOrder {
  urgency('Aciliyete göre'),
  newest('En yeni önce'),
  oldest('En eski önce'),
  distance('Merkezden teslimata en kısa kuş uçuşu mesafe'),
  nearestCenter('Bana en yakın merkez');

  const VolunteerTaskOrder(this.label);

  final String label;
}

class VolunteerTaskFilters {
  const VolunteerTaskFilters({
    this.urgency,
    this.status,
    this.order = VolunteerTaskOrder.urgency,
  });

  final RequestUrgency? urgency;
  final VolunteerDeliveryStatus? status;
  final VolunteerTaskOrder order;

  bool get isDefault =>
      urgency == null && status == null && order == VolunteerTaskOrder.urgency;

  VolunteerTaskFeed get personalFeed => switch (status) {
    VolunteerDeliveryStatus.delivered ||
    VolunteerDeliveryStatus.cancelled => VolunteerTaskFeed.history,
    _ => VolunteerTaskFeed.active,
  };

  static final _requestReference = RegExp(r'^#?ta\s*-\s*(\d+)$');

  List<VolunteerTask> apply(
    List<VolunteerTask> tasks, {
    required bool personal,
    required String query,
    Map<int, double>? centerDistances,
  }) {
    final search = foldWorkSearch(query);
    final reference = _requestReference.firstMatch(search)?.group(1);
    final requestId = reference == null ? null : int.tryParse(reference);
    if (reference != null && requestId == null) return [];
    final matches = tasks.indexed.where((entry) {
      final (_, task) = entry;
      return (!personal ||
              (status == null
                  ? task.status?.isActive == true
                  : task.status == status)) &&
          (urgency == null || task.urgency == urgency) &&
          (requestId != null
              ? task.requestId == requestId
              : _matchesSearch(task, search));
    }).toList();

    matches.sort((left, right) {
      final (leftIndex, a) = left;
      final (rightIndex, b) = right;
      final comparison = switch (order) {
        VolunteerTaskOrder.urgency => (b.urgency?.index ?? -1).compareTo(
          a.urgency?.index ?? -1,
        ),
        VolunteerTaskOrder.newest => _compare(
          _sortDate(a),
          _sortDate(b),
          descending: true,
        ),
        VolunteerTaskOrder.oldest => _compare(_sortDate(a), _sortDate(b)),
        VolunteerTaskOrder.distance => _compare(a.distanceKm, b.distanceKm),
        VolunteerTaskOrder.nearestCenter => _compare(
          centerDistances?[a.centerId],
          centerDistances?[b.centerId],
        ),
      };
      return comparison == 0 ? leftIndex.compareTo(rightIndex) : comparison;
    });
    return [for (final (_, task) in matches) task];
  }

  static bool _matchesSearch(VolunteerTask task, String search) {
    if (search.isEmpty) return true;
    if (search == '${task.requestId}') return true;
    final fields = [
      ?task.address,
      ?task.centerName,
      for (final supply in task.supplies) supply.name,
    ];
    return fields.any((field) => foldWorkSearch(field).contains(search));
  }

  static DateTime? _sortDate(VolunteerTask task) => switch (task.status) {
    VolunteerDeliveryStatus.delivered => task.deliveredAt,
    VolunteerDeliveryStatus.cancelled => task.cancelledAt,
    null => task.createdAt,
    _ => task.assignedAt,
  };

  static int _compare<T extends Comparable<T>>(
    T? a,
    T? b, {
    bool descending = false,
  }) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return descending ? b.compareTo(a) : a.compareTo(b);
  }
}
