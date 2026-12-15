import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/volunteer_task.dart';
import '../data/work_repository.dart';
import 'work_providers.dart';

const activeVolunteerTaskMessage =
    'Devam eden bir göreviniz bulunmaktadır. Yeni bir görev üstlenmeden önce '
    'mevcut görevinizi tamamlamanız veya uygun aşamada bırakmanız gerekmektedir.';

enum VolunteerClaimIssue {
  session('Oturum süreniz doldu. Lütfen tekrar giriş yapın.'),
  forbidden('Bu görevi üstlenme yetkiniz yok.'),
  unavailable('Bu görev artık üstlenmeye uygun değil.'),
  conflict(
    'Görevi başka bir gönüllü üstlenmiş olabilir. Güncel görevleri kontrol edin.',
  ),
  stock('Merkezde bu görev için yeterli stok bulunmuyor.'),
  active(activeVolunteerTaskMessage),
  connection('Bağlantı kesildi. Görev üstlenme sonucu hemen doğrulanamadı.'),
  timeout(
    'İstek zaman aşımına uğradı. Görev üstlenme sonucu hemen doğrulanamadı.',
  ),
  server(
    'Görev üstlenme işlemi doğrulanamadı. Güncel görev durumunu kontrol edin.',
  );

  const VolunteerClaimIssue(this.message);

  final String message;

  bool get uncertain => this == connection || this == timeout || this == server;

  bool get refreshRequired =>
      uncertain ||
      this == conflict ||
      this == unavailable ||
      this == active ||
      this == stock;

  static VolunteerClaimIssue fromError(Object error) {
    if (error is! DioException) return server;
    final response = error.response;
    return switch (response?.statusCode) {
      401 => session,
      403 => forbidden,
      404 => unavailable,
      409 => _conflict(response?.data),
      null => switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => timeout,
        _ => connection,
      },
      _ => server,
    };
  }

  static VolunteerClaimIssue _conflict(Object? body) {
    final detail = body is Map ? body['detail'] : null;
    if (detail is! String) return conflict;
    if (detail.startsWith('Stok yetersiz') ||
        detail.contains('stok kaydı yok')) {
      return stock;
    }
    if (detail.contains('tamamlanmamış bir görevi var')) return active;
    if (detail.contains('aktif eşleşmesi yok') ||
        detail.startsWith('Görev üstlenilemez: talep CANCELLED') ||
        detail.startsWith('Görev üstlenilemez: talep OPEN')) {
      return unavailable;
    }
    return conflict;
  }
}

class VolunteerClaimState {
  const VolunteerClaimState({
    this.requestId,
    this.deliveryId,
    this.issue,
    this.busy = false,
    this.needsVerification = false,
  });

  final int? requestId;
  final int? deliveryId;
  final VolunteerClaimIssue? issue;
  final bool busy;
  final bool needsVerification;
}

class VolunteerClaimResult {
  const VolunteerClaimResult.success(this.deliveryId) : sessionExpired = false;
  const VolunteerClaimResult.expired()
    : deliveryId = null,
      sessionExpired = true;

  final int? deliveryId;
  final bool sessionExpired;
}

final volunteerClaimProvider =
    NotifierProvider<VolunteerClaimController, VolunteerClaimState>(
      VolunteerClaimController.new,
    );

class VolunteerClaimController extends Notifier<VolunteerClaimState> {
  @override
  VolunteerClaimState build() {
    ref.watch(authenticatedApiSessionProvider);
    return const VolunteerClaimState();
  }

  Future<VolunteerClaimResult?> claim(int requestId) async {
    final session = ref.read(authenticatedApiSessionProvider);
    final user = ref.read(authenticatedUserProvider);
    if (state.busy ||
        state.needsVerification ||
        session == null ||
        user == null ||
        user.role != UserRole.volunteer) {
      return null;
    }

    final available = currentVolunteerTasks(
      ref.read(volunteerTasksProvider(VolunteerTaskFeed.available)),
    );
    final active = currentVolunteerTasks(
      ref.read(volunteerTasksProvider(VolunteerTaskFeed.active)),
    );
    if (available?.any((task) => task.requestId == requestId) != true ||
        active == null ||
        active.any((task) => task.status?.isActive == true)) {
      return null;
    }

    state = VolunteerClaimState(requestId: requestId, busy: true);
    try {
      final deliveryId = await ref
          .read(workRepositoryProvider)
          .claimVolunteerTask(requestId, session);
      if (!isCurrentApiSession(ref, session)) return null;
      ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.available));
      ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.active));
      return _complete(requestId, deliveryId);
    } catch (error) {
      final issue = VolunteerClaimIssue.fromError(error);
      if (issue == VolunteerClaimIssue.session) {
        if (!ref.mounted) return null;
        final current = ref.read(authenticatedUserProvider);
        if (current != null && !isCurrentApiSession(ref, session)) return null;
        if (isCurrentApiSession(ref, session)) {
          state = VolunteerClaimState(requestId: requestId, issue: issue);
        }
        return const VolunteerClaimResult.expired();
      }
      if (!isCurrentApiSession(ref, session)) return null;
      if (issue.refreshRequired) return _verify(session, requestId, issue);
      state = VolunteerClaimState(requestId: requestId, issue: issue);
      return null;
    }
  }

  Future<VolunteerClaimResult?> retryVerification() async {
    final session = ref.read(authenticatedApiSessionProvider);
    final user = ref.read(authenticatedUserProvider);
    final requestId = state.requestId;
    final issue = state.issue;
    if (!state.needsVerification ||
        state.busy ||
        requestId == null ||
        issue == null ||
        session == null ||
        user == null ||
        user.role != UserRole.volunteer) {
      return null;
    }
    return _verify(session, requestId, issue);
  }

  Future<VolunteerClaimResult?> _verify(
    ApiSession session,
    int requestId,
    VolunteerClaimIssue issue,
  ) async {
    state = VolunteerClaimState(
      requestId: requestId,
      issue: issue,
      busy: true,
      needsVerification: true,
    );
    try {
      // Availability may fail independently of the volunteer's own deliveries.
      ref
          .refresh(volunteerTasksProvider(VolunteerTaskFeed.available).future)
          .ignore();
      final active = await ref.refresh(
        volunteerTasksProvider(VolunteerTaskFeed.active).future,
      );
      if (!isCurrentApiSession(ref, session)) return null;
      final matches = active.where(
        (task) => task.requestId == requestId && task.status?.isActive == true,
      );
      final deliveryId = matches.singleOrNull?.deliveryId;
      if (issue.uncertain && deliveryId != null && deliveryId > 0) {
        return _complete(requestId, deliveryId);
      }
      state = VolunteerClaimState(requestId: requestId, issue: issue);
    } catch (_) {
      if (!isCurrentApiSession(ref, session)) return null;
      state = VolunteerClaimState(
        requestId: requestId,
        issue: issue,
        needsVerification: true,
      );
    }
    return null;
  }

  VolunteerClaimResult _complete(int requestId, int deliveryId) {
    ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.history));
    state = VolunteerClaimState(requestId: requestId, deliveryId: deliveryId);
    return VolunteerClaimResult.success(deliveryId);
  }
}

List<VolunteerTask>? currentVolunteerTasks(
  AsyncValue<List<VolunteerTask>> value,
) => value.isLoading || value.hasError ? null : value.value;
