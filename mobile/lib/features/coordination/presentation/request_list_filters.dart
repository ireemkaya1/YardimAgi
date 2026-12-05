import '../data/request_creation.dart';
import '../data/request_detail.dart';
import '../data/work_item.dart';
import '../data/work_repository.dart';

enum RequestOrder {
  urgency('Aciliyete göre'),
  newest('En yeni önce'),
  oldest('En eski önce');

  const RequestOrder(this.label);

  final String label;
}

enum RequestListShortcut {
  open,
  critical,
  personal,
  matched;

  WorkFeed get feed =>
      this == personal ? WorkFeed.myRequests : WorkFeed.openRequests;

  RequestListFilters get filters => switch (this) {
    open => const RequestListFilters(),
    critical => const RequestListFilters(urgency: RequestUrgency.critical),
    personal => const RequestListFilters(
      activeOnly: true,
      order: RequestOrder.newest,
    ),
    matched => const RequestListFilters(status: RequestStatus.matched),
  };
}

class RequestListFilters {
  const RequestListFilters({
    this.urgency,
    this.status,
    this.order = RequestOrder.urgency,
    this.activeOnly = false,
  });

  final RequestUrgency? urgency;
  final RequestStatus? status;
  final RequestOrder order;
  final bool activeOnly;

  bool get isDefault =>
      urgency == null &&
      status == null &&
      order == RequestOrder.urgency &&
      !activeOnly;

  List<WorkItem> apply(List<WorkItem> items, {required String query}) {
    final search = foldWorkSearch(query);
    final statusCode = status?.code;
    final urgencyCode = urgency?.code;
    final matches = items.indexed.where((entry) {
      final (_, item) = entry;
      final matchesStatus = statusCode != null
          ? item.status == statusCode
          : activeOnly
          ? isActiveRequest(item)
          : item.status != RequestStatus.delivered.code;
      return matchesStatus &&
          (urgencyCode == null || item.urgency == urgencyCode) &&
          (search.isEmpty ||
              _searchFields(
                item,
              ).any((field) => foldWorkSearch(field).contains(search)));
    }).toList();

    matches.sort((left, right) {
      final (leftIndex, a) = left;
      final (rightIndex, b) = right;
      final comparison = switch (order) {
        RequestOrder.urgency => (_urgencyRanks[b.urgency] ?? -1).compareTo(
          _urgencyRanks[a.urgency] ?? -1,
        ),
        RequestOrder.newest => _compareDates(
          a.createdAt,
          b.createdAt,
          newest: true,
        ),
        RequestOrder.oldest => _compareDates(
          a.createdAt,
          b.createdAt,
          newest: false,
        ),
      };
      return comparison == 0 ? leftIndex.compareTo(rightIndex) : comparison;
    });
    return [for (final (_, item) in matches) item];
  }
}

bool isActiveRequest(WorkItem item) =>
    switch (RequestStatus.fromCode(item.status)) {
      RequestStatus.open ||
      RequestStatus.matched ||
      RequestStatus.assigned ||
      RequestStatus.preparing ||
      RequestStatus.inTransit => true,
      _ => false,
    };

final _urgencyRanks = {
  for (final urgency in RequestUrgency.values) urgency.code: urgency.index,
};

String requestListId(int id) => '#TA-$id';

Iterable<String> _searchFields(WorkItem item) => [
  if (item.requestId case final id?) requestListId(id),
  ?item.address,
  ?item.description,
  for (final supply in item.supplies) supply.name,
];

String foldWorkSearch(String text) => text
    .trim()
    .replaceAll('I\u0307', 'i')
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase();

int _compareDates(DateTime? left, DateTime? right, {required bool newest}) {
  if (left == null) return right == null ? 0 : 1;
  if (right == null) return -1;
  return newest ? right.compareTo(left) : left.compareTo(right);
}
