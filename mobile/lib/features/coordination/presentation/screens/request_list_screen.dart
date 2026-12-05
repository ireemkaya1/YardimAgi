import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import '../../data/work_repository.dart';
import '../request_list_filters.dart';
import '../widgets/request_filters_sheet.dart';
import '../widgets/request_list_card.dart';
import '../widgets/work_filters_sheet.dart';
import '../widgets/work_list_controls.dart';
import '../work_providers.dart';

class RequestListScreen extends ConsumerStatefulWidget {
  const RequestListScreen({
    super.key,
    required this.onRequestSelected,
    this.shortcut,
  });

  final ValueChanged<int> onRequestSelected;
  final RequestListShortcut? shortcut;

  @override
  ConsumerState<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends ConsumerState<RequestListScreen> {
  final _search = TextEditingController();
  late WorkFeed _feed = widget.shortcut?.feed ?? WorkFeed.openRequests;
  late final _filters = {
    WorkFeed.openRequests: const RequestListFilters(),
    WorkFeed.myRequests: const RequestListFilters(),
    if (widget.shortcut case final shortcut?) shortcut.feed: shortcut.filters,
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickFilters() async {
    FocusScope.of(context).unfocus();
    final feed = _feed;
    final selected = await showWorkFilters<RequestListFilters>(
      context,
      (context) => RequestFiltersSheet(
        filters: _filters[feed]!,
        statuses: feed == WorkFeed.openRequests
            ? const [RequestStatus.open, RequestStatus.matched]
            : RequestStatus.values,
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _filters[feed] = selected);
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(workFeedProvider(WorkFeed.openRequests));
    final mine = ref.watch(workFeedProvider(WorkFeed.myRequests));
    final query = _search.text;
    final visibleOpen = open.value == null
        ? null
        : _filters[WorkFeed.openRequests]!.apply(open.value!, query: query);
    final visibleMine = mine.value == null
        ? null
        : _filters[WorkFeed.myRequests]!.apply(mine.value!, query: query);
    final isMine = _feed == WorkFeed.myRequests;
    final result = isMine ? mine : open;
    final visible = (isMine ? visibleMine : visibleOpen) ?? const <WorkItem>[];
    final filters = _filters[_feed]!;

    return RefreshIndicator(
      semanticsLabel: 'Listeyi yenile',
      onRefresh: () => ref
          .refresh(workFeedProvider(_feed).future)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      child: CustomScrollView(
        key: PageStorageKey(_feed),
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
                          key: const ValueKey(WorkFeed.openRequests),
                          label: 'Açık Talepler',
                          count: visibleOpen?.length,
                          selected: !isMine,
                          onTap: () => _selectFeed(WorkFeed.openRequests),
                        ),
                        WorkListTab(
                          key: const ValueKey(WorkFeed.myRequests),
                          label: 'Benim Taleplerim',
                          count: visibleMine?.length,
                          selected: isMine,
                          onTap: () => _selectFeed(WorkFeed.myRequests),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.md),
                    WorkListSearchBar(
                      searchKey: const ValueKey('request-search'),
                      controller: _search,
                      hint: 'Talep ara (açıklama, numara…)',
                      filterLabel: 'Talep filtreleri',
                      hasFilters: !filters.isDefault,
                      onSearchChanged: () => setState(() {}),
                      onFilterPressed: _pickFilters,
                    ),
                  ],
                ),
              ),
            ),
          ),
          result.when(
            loading: () =>
                _state(const AppStatePanel(title: 'Yükleniyor', loading: true)),
            error: (_, _) => _state(
              AppStatePanel(
                title: 'Liste yüklenemedi.',
                icon: Icons.cloud_off_outlined,
                tone: AppStatusTone.critical,
                action: OutlinedButton.icon(
                  onPressed: () => ref.invalidate(workFeedProvider(_feed)),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tekrar Dene'),
                ),
              ),
            ),
            data: (_) => visible.isEmpty
                ? _state(
                    AppStatePanel(
                      title: query.trim().isNotEmpty || !filters.isDefault
                          ? 'Eşleşen talep bulunamadı.'
                          : 'Gösterilecek talep yok.',
                      description: query.trim().isNotEmpty || !filters.isDefault
                          ? 'Yüklenen taleplerde arama veya filtrelerinizi değiştirerek tekrar deneyin.'
                          : null,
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
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpace.sm),
                      itemBuilder: (context, index) {
                        final item = visible[index];
                        final id = item.requestId;
                        return AppContent(
                          child: RequestListCard(
                            key: id == null ? null : ValueKey(id),
                            item: item,
                            onTap: id == null
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    widget.onRequestSelected(id);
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

  void _selectFeed(WorkFeed feed) {
    if (_feed == feed) return;
    FocusScope.of(context).unfocus();
    setState(() => _feed = feed);
  }

  Widget _state(Widget panel) => SliverToBoxAdapter(
    child: AppContent(
      child: Padding(padding: const EdgeInsets.all(AppSpace.xl), child: panel),
    ),
  );
}
