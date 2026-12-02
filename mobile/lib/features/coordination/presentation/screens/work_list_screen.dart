import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/work_repository.dart';
import '../widgets/work_card.dart';
import '../work_providers.dart';

class WorkListScreen extends ConsumerStatefulWidget {
  const WorkListScreen({super.key, required this.isTask});

  final bool isTask;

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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(widget.isTask ? 'Uygun Görevler' : 'Açık Talepler'),
              ),
              ButtonSegment(
                value: true,
                label: Text(widget.isTask ? 'Görevlerim' : 'Benim Taleplerim'),
              ),
            ],
            showSelectedIcon: false,
            selected: {_mine},
            onSelectionChanged: (value) => setState(() => _mine = value.single),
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
                child: CircularProgressIndicator(semanticsLabel: 'Yükleniyor'),
              ),
              error: (_, _) => _message(
                'Liste yüklenemedi.',
                action: TextButton(
                  onPressed: () => ref.invalidate(workFeedProvider(feed)),
                  child: const Text('Tekrar Dene'),
                ),
              ),
              data: (items) => items.isEmpty
                  ? _message(
                      widget.isTask
                          ? 'Gösterilecek görev yok.'
                          : 'Gösterilecek talep yok.',
                    )
                  : ListView.builder(
                      key: PageStorageKey(feed),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      itemBuilder: (context, index) =>
                          WorkCard(item: items[index], isTask: widget.isTask),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _message(String message, {Widget? action}) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(24),
    children: [
      Text(message, textAlign: TextAlign.center),
      if (action != null) Center(child: action),
    ],
  );
}
