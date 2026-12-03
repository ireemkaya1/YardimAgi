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
import '../work_providers.dart';

class RequestListScreen extends ConsumerStatefulWidget {
  const RequestListScreen({super.key, required this.onRequestSelected});

  static const headerColor = Color(0xFF056347);

  final ValueChanged<int> onRequestSelected;

  @override
  ConsumerState<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends ConsumerState<RequestListScreen> {
  final _search = TextEditingController();
  WorkFeed _feed = WorkFeed.openRequests;
  final _filters = {
    WorkFeed.openRequests: const RequestListFilters(),
    WorkFeed.myRequests: const RequestListFilters(),
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickFilters() async {
    FocusScope.of(context).unfocus();
    final feed = _feed;
    final selected = await showModalBottomSheet<RequestListFilters>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      constraints: const BoxConstraints(maxWidth: AppSpace.contentWidth),
      builder: (context) => RequestFiltersSheet(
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

    return ColoredBox(
      color: AppPalette.softMint,
      child: RefreshIndicator(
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
              child: ColoredBox(
                color: RequestListScreen.headerColor,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppPalette.softMint,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(26),
                    ),
                  ),
                  child: AppContent(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      child: Column(
                        children: [
                          DecoratedBox(
                            decoration: const ShapeDecoration(
                              color: AppPalette.mint,
                              shape: StadiumBorder(),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _RequestTab(
                                    key: const ValueKey(WorkFeed.openRequests),
                                    label: 'Açık Talepler',
                                    count: visibleOpen?.length,
                                    selected: !isMine,
                                    onTap: () =>
                                        _selectFeed(WorkFeed.openRequests),
                                  ),
                                  _RequestTab(
                                    key: const ValueKey(WorkFeed.myRequests),
                                    label: 'Benim Taleplerim',
                                    count: visibleMine?.length,
                                    selected: isMine,
                                    onTap: () =>
                                        _selectFeed(WorkFeed.myRequests),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          Row(
                            children: [
                              Expanded(child: _searchField(query)),
                              const SizedBox(width: AppSpace.sm),
                              IconButton.filledTonal(
                                tooltip: filters.isDefault
                                    ? 'Talep filtreleri'
                                    : 'Talep filtreleri, etkin filtreler var',
                                style: IconButton.styleFrom(
                                  minimumSize: const Size.square(48),
                                  backgroundColor: filters.isDefault
                                      ? AppPalette.mint
                                      : AppPalette.emerald,
                                  foregroundColor: filters.isDefault
                                      ? AppPalette.emerald
                                      : Colors.white,
                                ),
                                onPressed: _pickFilters,
                                icon: const Icon(Icons.filter_alt_outlined),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            result.when(
              loading: () => _state(
                const AppStatePanel(title: 'Yükleniyor', loading: true),
              ),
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
                        description:
                            query.trim().isNotEmpty || !filters.isDefault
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
      ),
    );
  }

  void _selectFeed(WorkFeed feed) {
    if (_feed == feed) return;
    FocusScope.of(context).unfocus();
    setState(() => _feed = feed);
  }

  Widget _searchField(String query) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.sheet)),
      borderSide: BorderSide(color: AppPalette.mintOutline),
    );
    return TextField(
      key: const ValueKey('request-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Talep ara (açıklama, numara…)',
        isDense: true,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AppPalette.emerald, width: 1.5),
        ),
        fillColor: AppPalette.softMint,
        prefixIcon: const Icon(Icons.search_rounded, color: AppPalette.emerald),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Aramayı temizle',
                onPressed: () => setState(_search.clear),
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    );
  }

  Widget _state(Widget panel) => SliverToBoxAdapter(
    child: AppContent(
      child: Padding(padding: const EdgeInsets.all(AppSpace.xl), child: panel),
    ),
  );
}

class _RequestTab extends StatelessWidget {
  const _RequestTab({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? RequestListScreen.headerColor : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.xs,
              ),
              child: Center(
                child: Text(
                  count == null ? label : '$label ($count)',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? Colors.white : AppPalette.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
