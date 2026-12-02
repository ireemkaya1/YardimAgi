import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../auth/domain/auth_user.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/work_repository.dart';
import '../work_providers.dart';

class WorkHomeScreen extends ConsumerWidget {
  const WorkHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    final attendant = user.role == UserRole.attendant;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(user.name, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        if (attendant && user.center != null) Text('Merkez: ${user.center}'),
        if (!attendant) const Text('Gönüllü görevlerinizi buradan takip edin.'),
        const SizedBox(height: 24),
        if (attendant)
          const _Summary(
            feed: WorkFeed.openRequests,
            title: 'Açık talepler',
            unit: 'listelenen talep',
          )
        else ...[
          const _Summary(
            feed: WorkFeed.availableTasks,
            title: 'Uygun görevler',
            unit: 'görev',
          ),
          const _Summary(
            feed: WorkFeed.myTasks,
            title: 'Aktif görevlerim',
            unit: 'görev',
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => context.goNamed(attendant ? 'requests' : 'tasks'),
          icon: const Icon(Icons.list_alt_outlined),
          label: Text(attendant ? 'Talepleri Gör' : 'Görevleri Gör'),
        ),
      ],
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary({required this.feed, required this.title, required this.unit});

  final WorkFeed feed;
  final String title;
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(workFeedProvider(feed));
    return Card(
      child: ListTile(
        title: Text(title),
        subtitle: result.when(
          data: (items) => Text('${items.length} $unit'),
          loading: () => const Text('Yükleniyor…'),
          error: (_, _) => const Text('Özet yüklenemedi.'),
        ),
        trailing: result.hasError
            ? IconButton(
                tooltip: 'Tekrar Dene',
                onPressed: () => ref.invalidate(workFeedProvider(feed)),
                icon: const Icon(Icons.refresh),
              )
            : null,
      ),
    );
  }
}
