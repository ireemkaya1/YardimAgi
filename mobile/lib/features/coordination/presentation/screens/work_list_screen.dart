import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/work_repository.dart';
import '../widgets/work_card.dart';
import '../work_providers.dart';

class WorkListScreen extends ConsumerStatefulWidget {
  const WorkListScreen({super.key, this.initialMine = false});

  final bool initialMine;

  @override
  ConsumerState<WorkListScreen> createState() => _WorkListScreenState();
}

class _WorkListScreenState extends ConsumerState<WorkListScreen> {
  late bool _mine = widget.initialMine;

  @override
  Widget build(BuildContext context) {
    final feed = _mine ? VolunteerTaskFeed.active : VolunteerTaskFeed.available;
    final provider = volunteerTasksProvider(feed);
    final result = ref.watch(provider);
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
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('Uygun Görevler', textAlign: TextAlign.center),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('Görevlerim', textAlign: TextAlign.center),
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
                    .refresh(provider.future)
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
                      onPressed: () => ref.invalidate(provider),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Tekrar Dene'),
                    ),
                  ),
                ),
                data: (items) => items.isEmpty
                    ? _message(
                        const AppStatePanel(
                          title: 'Gösterilecek görev yok.',
                          icon: Icons.assignment_outlined,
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
                        itemBuilder: (context, index) =>
                            WorkCard(item: items[index]),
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
