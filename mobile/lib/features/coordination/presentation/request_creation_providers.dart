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

class RequestSubmissionUncertain implements Exception {
  const RequestSubmissionUncertain({required this.listRefreshed});

  final bool listRefreshed;

  String get message => listRefreshed
      ? 'Talep sonucu doğrulanamadı. Benim Taleplerim listesi yenilendi. Yeniden göndermeden önce listeyi kontrol edin.'
      : 'Talep sonucu doğrulanamadı ve Benim Taleplerim listesi yenilenemedi.';
}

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
    } catch (error) {
      if (!isCurrentApiSession(ref, session)) return null;
      if (error is FormatException ||
          (error is DioException &&
              error.response == null &&
              switch (error.type) {
                DioExceptionType.connectionError ||
                DioExceptionType.connectionTimeout ||
                DioExceptionType.sendTimeout ||
                DioExceptionType.receiveTimeout => true,
                _ => false,
              })) {
        var listRefreshed = false;
        final personal = workFeedProvider(WorkFeed.myRequests);
        ref.invalidate(personal);
        final subscription = ref.listen(personal.future, (_, _) {});
        try {
          await subscription.read();
          listRefreshed = true;
        } catch (_) {
          // A failed read leaves the original write outcome unknown.
        } finally {
          subscription.close();
        }
        if (!isCurrentApiSession(ref, session)) return null;
        throw RequestSubmissionUncertain(listRefreshed: listRefreshed);
      }
      rethrow;
    } finally {
      if (isCurrentApiSession(ref, session)) state = false;
    }
  }
}
