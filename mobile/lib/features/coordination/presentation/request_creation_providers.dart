import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/request_creation.dart';
import '../data/work_repository.dart';
import 'work_providers.dart';

final aidCategoriesProvider = FutureProvider.autoDispose<List<AidCategory>>((
  ref,
) {
  final user = ref.watch(authenticatedUserProvider);
  if (user?.role != UserRole.attendant) return const [];
  final cancellation = CancelToken();
  ref.onDispose(cancellation.cancel);
  return ref.watch(workRepositoryProvider).categories(cancellation);
}, retry: (_, _) => null);

final requestSubmissionProvider = NotifierProvider<RequestSubmission, bool>(
  RequestSubmission.new,
);

class RequestSubmission extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authenticatedApiSessionProvider);
    return false;
  }

  Future<int?> submit(RequestDraft draft) async {
    final user = ref.read(authenticatedUserProvider);
    final session = ref.read(authenticatedApiSessionProvider);
    if (state || session == null || user?.role != UserRole.attendant) {
      return null;
    }
    state = true;
    try {
      final id = await ref
          .read(workRepositoryProvider)
          .createRequest(draft, session);
      if (!isCurrentApiSession(ref, session)) return null;
      ref.invalidate(workFeedProvider(WorkFeed.openRequests));
      ref.invalidate(workFeedProvider(WorkFeed.myRequests));
      return id;
    } catch (_) {
      if (!isCurrentApiSession(ref, session)) return null;
      rethrow;
    } finally {
      if (isCurrentApiSession(ref, session)) state = false;
    }
  }
}
