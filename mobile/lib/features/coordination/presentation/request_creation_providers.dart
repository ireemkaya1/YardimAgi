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
  final user = ref.watch(authControllerProvider.select((state) => state.user));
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
  bool build() => false;

  Future<int?> submit(RequestDraft draft) async {
    final auth = ref.read(authControllerProvider);
    if (state ||
        auth.status != AuthStatus.authenticated ||
        auth.user?.role != UserRole.attendant) {
      return null;
    }
    state = true;
    try {
      final id = await ref.read(workRepositoryProvider).createRequest(draft);
      if (ref.mounted) {
        ref.invalidate(workFeedProvider(WorkFeed.openRequests));
        ref.invalidate(workFeedProvider(WorkFeed.myRequests));
      }
      return id;
    } finally {
      if (ref.mounted) state = false;
    }
  }
}
