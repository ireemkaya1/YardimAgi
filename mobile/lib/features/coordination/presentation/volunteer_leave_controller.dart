import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/work_repository.dart';
import 'work_providers.dart';

String? validateVolunteerLeaveReason(String? value) =>
    (value?.trim().runes.length ?? 0) < 3
    ? 'Görevi bırakma nedeni en az 3 karakter olmalıdır.'
    : null;

enum VolunteerLeaveIssue {
  session('Oturum süreniz doldu. Lütfen tekrar giriş yapın.'),
  forbidden(
    'Bu görevi bırakma yetkiniz yok veya teslimat bu aşamada bırakılamıyor.',
  ),
  stale(
    'Görevin durumu değişmiş olabilir. Güncel teslimat bilgilerini kontrol edin.',
  ),
  reason('Bırakma nedeni kabul edilmedi. En az 3 karakter girin.'),
  timeout(
    'İstek zaman aşımına uğradı. Tekrar denemeden önce güncel görev durumunu kontrol edin.',
  ),
  connection(
    'Sunucuya bağlanılamadı. Tekrar denemeden önce güncel görev durumunu kontrol edin.',
  ),
  server(
    'Görevin bırakıldığı doğrulanamadı. Güncel görev durumunu kontrol edin.',
  );

  const VolunteerLeaveIssue(this.message);

  final String message;

  bool get needsRefresh => this != session && this != reason;

  static VolunteerLeaveIssue fromError(Object error) {
    if (error is! DioException) return server;
    return switch (error.response?.statusCode) {
      400 => reason,
      401 => session,
      403 => forbidden,
      404 || 409 || 422 => stale,
      null => switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => timeout,
        _ => connection,
      },
      _ => server,
    };
  }
}

class VolunteerLeaveState {
  const VolunteerLeaveState({
    this.deliveryId,
    this.issue,
    this.busy = false,
    this.needsVerification = false,
  });

  final int? deliveryId;
  final VolunteerLeaveIssue? issue;
  final bool busy;
  final bool needsVerification;
}

enum VolunteerLeaveResult { left, sessionExpired }

final volunteerLeaveProvider =
    NotifierProvider<VolunteerLeaveController, VolunteerLeaveState>(
      VolunteerLeaveController.new,
    );

class VolunteerLeaveController extends Notifier<VolunteerLeaveState> {
  final _active = volunteerTasksProvider(VolunteerTaskFeed.active);

  @override
  VolunteerLeaveState build() {
    ref.watch(
      authControllerProvider.select(
        (auth) => auth.status == AuthStatus.authenticated ? auth.user : null,
      ),
    );
    return const VolunteerLeaveState();
  }

  Future<VolunteerLeaveResult?> leave(int deliveryId, String input) async {
    final user = _volunteer;
    if (user == null ||
        state.busy ||
        state.needsVerification ||
        validateVolunteerLeaveReason(input) != null) {
      return null;
    }
    if (state.deliveryId == deliveryId &&
        state.issue == VolunteerLeaveIssue.forbidden) {
      return null;
    }
    final active = ref.read(_active);
    if (active.isLoading ||
        active.hasError ||
        active.asData?.value.any(
              (task) =>
                  task.deliveryId == deliveryId &&
                  task.status?.canVolunteerLeave == true,
            ) !=
            true) {
      return null;
    }

    state = VolunteerLeaveState(deliveryId: deliveryId, busy: true);
    try {
      await ref
          .read(workRepositoryProvider)
          .leaveVolunteerDelivery(deliveryId, input.trim());
      if (!_sameSession(user)) return null;
      for (final feed in VolunteerTaskFeed.values) {
        ref.invalidate(volunteerTasksProvider(feed));
      }
      state = const VolunteerLeaveState();
      return VolunteerLeaveResult.left;
    } catch (error) {
      final issue = VolunteerLeaveIssue.fromError(error);
      if (issue == VolunteerLeaveIssue.session) {
        if (!ref.mounted) return null;
        final current = ref.read(authControllerProvider).user;
        if (current != null && !identical(current, user)) return null;
        if (_sameSession(user)) {
          state = VolunteerLeaveState(deliveryId: deliveryId, issue: issue);
        }
        return VolunteerLeaveResult.sessionExpired;
      }
      if (!_sameSession(user)) return null;
      if (issue.needsRefresh) {
        await _verify(user, deliveryId, issue);
      } else {
        state = VolunteerLeaveState(deliveryId: deliveryId, issue: issue);
      }
      return null;
    }
  }

  Future<void> retryVerification() async {
    final user = _volunteer;
    final deliveryId = state.deliveryId;
    final issue = state.issue;
    if (user == null ||
        state.busy ||
        !state.needsVerification ||
        deliveryId == null ||
        issue == null) {
      return;
    }
    await _verify(user, deliveryId, issue);
  }

  Future<void> _verify(
    AuthUser user,
    int deliveryId,
    VolunteerLeaveIssue issue,
  ) async {
    state = VolunteerLeaveState(
      deliveryId: deliveryId,
      issue: issue,
      busy: true,
      needsVerification: true,
    );
    ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.available));
    ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.history));
    var failed = false;
    try {
      await ref.refresh(_active.future).then<void>((_) {});
    } catch (_) {
      failed = true;
    }
    if (_sameSession(user)) {
      state = VolunteerLeaveState(
        deliveryId: deliveryId,
        issue: issue,
        needsVerification: failed,
      );
    }
  }

  AuthUser? get _volunteer {
    final auth = ref.read(authControllerProvider);
    return auth.status == AuthStatus.authenticated &&
            auth.user?.role == UserRole.volunteer
        ? auth.user
        : null;
  }

  bool _sameSession(AuthUser user) =>
      ref.mounted && identical(_volunteer, user);
}
