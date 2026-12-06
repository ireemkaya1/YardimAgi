import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/nearby_task_distances.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../nearby_tasks_controller.dart';
import '../volunteer_task_filters.dart';
import '../widgets/nearby_tasks_control.dart';
import '../widgets/volunteer_task_card.dart';
import '../widgets/work_filters_sheet.dart';
import '../widgets/work_list_controls.dart';
import '../work_providers.dart';

class VolunteerTaskListScreen extends ConsumerStatefulWidget {
  const VolunteerTaskListScreen({
    super.key,
    this.initialMine = false,
    required this.onOpenTask,
    required this.onOpenDelivery,
  });

  final bool initialMine;
  final ValueChanged<int> onOpenTask;
  final ValueChanged<int> onOpenDelivery;

  @override
  ConsumerState<VolunteerTaskListScreen> createState() =>
      _VolunteerTaskListScreenState();
}

class _VolunteerTaskListScreenState
    extends ConsumerState<VolunteerTaskListScreen> {
  final _search = TextEditingController();
  late bool _mine = widget.initialMine;
  VolunteerTaskFilters _availableFilters = const VolunteerTaskFilters();
  VolunteerTaskFilters _personalFilters = const VolunteerTaskFilters();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _selectTab(bool mine) {
    if (_mine == mine) return;
    FocusScope.of(context).unfocus();
    setState(() => _mine = mine);
  }

  Future<void> _pickFilters() async {
    FocusScope.of(context).unfocus();
    final mine = _mine;
    final filters = mine ? _personalFilters : _availableFilters;
    final selected =
        await showWorkFilters<({VolunteerTaskFilters filters, bool cleared})>(
          context,
          (context) =>
              WorkFiltersSheet<VolunteerDeliveryStatus, VolunteerTaskOrder>(
                initial: (
                  urgency: filters.urgency,
                  status: filters.status,
                  order: filters.order,
                  cleared: false,
                ),
                defaultOrder: VolunteerTaskOrder.urgency,
                statuses: mine ? VolunteerDeliveryStatus.values : const [],
                statusTitle: 'Teslimat durumu',
                statusLabel: (status) => status.label,
                orders: mine
                    ? const [
                        VolunteerTaskOrder.urgency,
                        VolunteerTaskOrder.newest,
                        VolunteerTaskOrder.oldest,
                      ]
                    : VolunteerTaskOrder.values,
                orderLabel: (order) => order.label,
                orderIcon: (order) => switch (order) {
                  VolunteerTaskOrder.urgency => Icons.flag_outlined,
                  VolunteerTaskOrder.newest => Icons.south_rounded,
                  VolunteerTaskOrder.oldest => Icons.north_rounded,
                  VolunteerTaskOrder.distance => Icons.straighten_rounded,
                  VolunteerTaskOrder.nearestCenter => Icons.my_location_rounded,
                },
                onApply: (result) => Navigator.pop(context, (
                  filters: VolunteerTaskFilters(
                    urgency: result.urgency,
                    status: result.status,
                    order: result.order,
                  ),
                  cleared: result.cleared,
                )),
              ),
        );
    if (!mounted || selected == null) return;
    setState(() {
      if (mine) {
        _personalFilters = selected.filters;
      } else {
        _availableFilters = selected.filters;
      }
    });
    if (!mine && selected.cleared) {
      ref.read(nearbyTasksProvider.notifier).resetFilter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableProvider = volunteerTasksProvider(
      VolunteerTaskFeed.available,
    );
    final personalProvider = volunteerTasksProvider(
      _personalFilters.personalFeed,
    );
    final query = _search.text;
    final nearby = ref.watch(nearbyTasksProvider);
    final centerState = ref.watch(nearbyCenterDistancesProvider);
    final centerDistances =
        centerState == null || centerState.hasError || centerState.isLoading
        ? null
        : centerState.asData?.value;
    final nearbyApplied = nearby.enabled && centerDistances != null;
    final availableResults = ref.watch(availableProvider).whenData((tasks) {
      final matches = _availableFilters.apply(
        tasks,
        personal: false,
        query: query,
        centerDistances: centerDistances,
      );
      return !nearby.enabled || centerDistances == null
          ? (tasks: matches, unresolved: 0)
          : withinPickupRadius(
              matches,
              centerDistances,
              nearby.radiusKm.toDouble(),
            );
    });
    final available = availableResults.whenData((result) => result.tasks);
    final personal = ref
        .watch(personalProvider)
        .whenData(
          (tasks) =>
              _personalFilters.apply(tasks, personal: true, query: query),
        );
    final provider = _mine ? personalProvider : availableProvider;
    final visible = _mine ? personal : available;
    final filters = _mine ? _personalFilters : _availableFilters;
    final searching = query.trim().isNotEmpty || !filters.isDefault;

    return RefreshIndicator(
      semanticsLabel: 'Listeyi yenile',
      onRefresh: () => ref
          .refresh(provider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      child: CustomScrollView(
        key: PageStorageKey(_mine),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: AppContent(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  children: [
                    WorkListTabs(
                      tabs: [
                        WorkListTab(
                          key: const ValueKey('task-tab-available'),
                          label: 'Uygun Görevler',
                          count: _resolvedCount(available),
                          selected: !_mine,
                          onTap: () => _selectTab(false),
                        ),
                        WorkListTab(
                          key: const ValueKey('task-tab-personal'),
                          label: 'Görevlerim',
                          count: _resolvedCount(personal),
                          selected: _mine,
                          onTap: () => _selectTab(true),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.md),
                    WorkListSearchBar(
                      searchKey: const ValueKey('task-search'),
                      controller: _search,
                      hint: 'Görev ara (adres, numara…)',
                      filterLabel: 'Görev filtreleri',
                      hasFilters:
                          !filters.isDefault || (!_mine && nearby.enabled),
                      onSearchChanged: () => setState(() {}),
                      onFilterPressed: _pickFilters,
                    ),
                    if (!_mine) ...[
                      const SizedBox(height: AppSpace.sm),
                      NearbyTasksControl(
                        state: nearby,
                        onEnabledChanged: ref
                            .read(nearbyTasksProvider.notifier)
                            .setEnabled,
                        onRadiusChanged: ref
                            .read(nearbyTasksProvider.notifier)
                            .setRadius,
                        onRefresh: ref
                            .read(nearbyTasksProvider.notifier)
                            .refresh,
                        onSettings: ref
                            .read(nearbyTasksProvider.notifier)
                            .openSettings,
                        onRetryCenters: () =>
                            ref.invalidate(volunteerCentersProvider),
                        centersLoading: centerState?.isLoading ?? false,
                        centersFailed:
                            centerState?.hasError == true &&
                            centerState?.isLoading == false,
                        unresolved:
                            availableResults.asData?.value.unresolved ?? 0,
                        needsLocationForSorting:
                            _availableFilters.order ==
                                VolunteerTaskOrder.nearestCenter &&
                            nearby.point == null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          visible.when(
            skipLoadingOnRefresh: false,
            loading: () =>
                _state(const AppStatePanel(title: 'Yükleniyor', loading: true)),
            error: (_, _) => _state(
              AppStatePanel(
                title: 'Liste yüklenemedi.',
                icon: Icons.cloud_off_outlined,
                tone: AppStatusTone.critical,
                action: OutlinedButton.icon(
                  onPressed: () => ref.invalidate(provider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tekrar Dene'),
                ),
              ),
            ),
            data: (tasks) => tasks.isEmpty
                ? _state(
                    AppStatePanel(
                      title: !_mine && nearbyApplied
                          ? 'Seçilen mesafede uygun görev bulunamadı.'
                          : searching
                          ? 'Eşleşen görev bulunamadı.'
                          : 'Gösterilecek görev yok.',
                      icon: Icons.inbox_outlined,
                    ),
                  )
                : SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.lg,
                      0,
                      AppSpace.lg,
                      AppSpace.xl,
                    ),
                    sliver: SliverList.separated(
                      itemCount: tasks.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpace.sm),
                      itemBuilder: (_, index) {
                        final task = tasks[index];
                        final deliveryId = task.deliveryId;
                        return AppContent(
                          child: VolunteerTaskCard(
                            key: ValueKey(task.deliveryId ?? task.requestId),
                            task: task,
                            volunteerDistanceKm: _mine
                                ? null
                                : centerDistances?[task.centerId],
                            onTap: _mine && deliveryId == null
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    if (_mine && deliveryId != null) {
                                      widget.onOpenDelivery(deliveryId);
                                    } else {
                                      widget.onOpenTask(task.requestId);
                                    }
                                  },
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  int? _resolvedCount(AsyncValue<List<VolunteerTask>> tasks) =>
      tasks.isLoading || tasks.hasError ? null : tasks.value?.length;

  Widget _state(Widget panel) => SliverToBoxAdapter(
    child: AppContent(
      child: Padding(padding: const EdgeInsets.all(AppSpace.xl), child: panel),
    ),
  );
}
