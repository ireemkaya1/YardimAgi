import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/work_repository.dart';
import '../widgets/work_card.dart';
import '../work_providers.dart';

class WorkListScreen extends ConsumerStatefulWidget {
  const WorkListScreen({
    super.key,
    required this.isTask,
    this.onRequestSelected,
  });

  final bool isTask;
  final ValueChanged<int>? onRequestSelected;

  @override
  ConsumerState<WorkListScreen> createState() => _WorkListScreenState();
}

class _WorkListScreenState extends ConsumerState<WorkListScreen> {
  bool _mine = false;

  @override
  Widget build(BuildContext context) {
    final feed = widget.isTask
        ? (_mine ? WorkFeed.myTasks : WorkFeed.availableTasks)
        : (_mine ? WorkFeed.myRequests : WorkFeed.openRequests);
    final result = ref.watch(workFeedProvider(feed));
    return AppContent(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              AppSpace.lg,
              AppSpace.page,
              AppSpace.md,
            ),
            child: SegmentedButton<bool>(
              expandedInsets: EdgeInsets.zero,
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(
                    widget.isTask ? 'Uygun Görevler' : 'Açık Talepler',
                    textAlign: TextAlign.center,
                  ),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(
                    widget.isTask ? 'Görevlerim' : 'Benim Taleplerim',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              showSelectedIcon: false,
              selected: {_mine},
              onSelectionChanged: (value) =>
                  setState(() => _mine = value.single),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              semanticsLabel: 'Listeyi yenile',
              onRefresh: () async {
                await ref
                    .refresh(workFeedProvider(feed).future)
                    .then<void>((_) {}, onError: (Object _, StackTrace _) {});
              },
              child: result.when(
                loading: () => const Center(
                  child: AppStatePanel(title: 'Yükleniyor', loading: true),
                ),
                error: (_, _) => _message(
                  AppStatePanel(
                    title: 'Liste yüklenemedi.',
                    icon: Icons.cloud_off_outlined,
                    tone: AppStatusTone.critical,
                    action: OutlinedButton.icon(
                      onPressed: () => ref.invalidate(workFeedProvider(feed)),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Tekrar Dene'),
                    ),
                  ),
                ),
                data: (items) => items.isEmpty
                    ? _message(
                        AppStatePanel(
                          title: widget.isTask
                              ? 'Gösterilecek görev yok.'
                              : 'Gösterilecek talep yok.',
                          icon: widget.isTask
                              ? Icons.assignment_outlined
                              : Icons.inbox_outlined,
                        ),
                      )
                    : ListView.builder(
                        key: PageStorageKey(feed),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.page,
                          0,
                          AppSpace.page,
                          AppSpace.xl,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final id = item.requestId;
                          final onRequestSelected = widget.onRequestSelected;
                          return WorkCard(
                            item: item,
                            isTask: widget.isTask,
                            onTap: id == null || onRequestSelected == null
                                ? null
                                : () => onRequestSelected(id),
                          );
                        },
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(Widget panel) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(
      AppSpace.xl,
      AppSpace.section,
      AppSpace.xl,
      AppSpace.xl,
    ),
    children: [panel],
  );
}
