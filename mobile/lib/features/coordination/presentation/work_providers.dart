import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/request_detail.dart';
import '../data/volunteer_task.dart';
import '../data/work_item.dart';
import '../data/work_repository.dart';

final workRepositoryProvider = Provider(
  (ref) => WorkRepository(ref.watch(apiClientProvider)),
);

final workFeedProvider = FutureProvider.autoDispose
    .family<List<WorkItem>, WorkFeed>((ref, feed) {
      final user = ref.watch(
        authControllerProvider.select((state) => state.user),
      );
      if (user?.role != feed.role) return const [];
      final cancellation = CancelToken();
      ref.onDispose(cancellation.cancel);
      return ref.watch(workRepositoryProvider).load(feed, cancellation);
    }, retry: (_, _) => null);

final volunteerTasksProvider = FutureProvider.autoDispose
    .family<List<VolunteerTask>, VolunteerTaskFeed>((ref, feed) {
      final user = ref.watch(
        authControllerProvider.select((state) => state.user),
      );
      if (user?.role != UserRole.volunteer) return const [];
      final cancellation = CancelToken();
      ref.onDispose(cancellation.cancel);
      return ref
          .watch(workRepositoryProvider)
          .volunteerTasks(feed, cancellation);
    }, retry: (_, _) => null);

final volunteerCentersProvider =
    FutureProvider.autoDispose<Map<int, VolunteerPickupCenter>>((ref) {
      final user = ref.watch(
        authControllerProvider.select((state) => state.user),
      );
      if (user?.role != UserRole.volunteer) return const {};
      final cancellation = CancelToken();
      ref.onDispose(cancellation.cancel);
      return ref.watch(workRepositoryProvider).volunteerCenters(cancellation);
    }, retry: (_, _) => null);

final requestDetailProvider = FutureProvider.autoDispose
    .family<RequestDetail?, int>((ref, id) {
      final user = ref.watch(
        authControllerProvider.select((state) => state.user),
      );
      if (user?.role != UserRole.attendant) return null;
      final cancellation = CancelToken();
      ref.onDispose(cancellation.cancel);
      return ref.watch(workRepositoryProvider).requestDetail(id, cancellation);
    }, retry: (_, _) => null);
