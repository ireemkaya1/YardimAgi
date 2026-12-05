import 'package:flutter/material.dart';

import '../../data/request_detail.dart';
import '../request_list_filters.dart';
import 'work_filters_sheet.dart';

class RequestFiltersSheet extends StatelessWidget {
  const RequestFiltersSheet({
    super.key,
    required this.filters,
    required this.statuses,
  });

  final RequestListFilters filters;
  final List<RequestStatus> statuses;

  @override
  Widget build(BuildContext context) =>
      WorkFiltersSheet<RequestStatus, RequestOrder>(
        initial: (
          urgency: filters.urgency,
          status: filters.status,
          order: filters.order,
          cleared: false,
        ),
        defaultOrder: RequestOrder.urgency,
        statuses: statuses,
        statusTitle: 'Talep durumu',
        statusLabel: (status) => status.label,
        orders: RequestOrder.values,
        orderLabel: (order) => order.label,
        orderIcon: (order) => switch (order) {
          RequestOrder.urgency => Icons.flag_outlined,
          RequestOrder.newest => Icons.south_rounded,
          RequestOrder.oldest => Icons.north_rounded,
        },
        dragHandleKey: const ValueKey('request-filter-drag-handle'),
        notice: 'Filtreler yüklenen sonuçlara uygulanır (en fazla 50 talep).',
        onApply: (result) => Navigator.pop(
          context,
          RequestListFilters(
            urgency: result.urgency,
            status: result.status,
            order: result.order,
            activeOnly: filters.activeOnly && !result.cleared,
          ),
        ),
      );
}
