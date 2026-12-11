import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/volunteer_task.dart';
import '../data/work_repository.dart';
import 'volunteer_leave_controller.dart';
import 'work_providers.dart';

const dropoffQrUnavailable =
    'Bu oturumda teslimat QR kodu yok. Yeni bir kod oluşturup teslimatı doğrulayacak görevliye gösterebilirsiniz.';

enum PickupQrIssue {
  invalid('Geçersiz paket QR kodu. Yardım merkezinin verdiği kodu okutun.'),
  wrongDelivery(
    'Bu QR kodu başka bir teslimata ait. Paketin kodunu kontrol edin.',
  ),
  used('QR kodu kullanılmış veya iptal edilmiş. Yardım merkeziyle görüşün.'),
  expired('QR kodunun süresi dolmuş. Yardım merkeziyle görüşün.'),
  forbidden('Bu paketi teslim almaya yetkiniz yok.'),
  changed('Teslimatın aşaması değişti. Güncel görev durumunu kontrol edin.'),
  timeout('İstek zaman aşımına uğradı. İşlemin sonucu kesinleşmedi.'),
  connection(
    'Bağlantı kesildi. Paketin teslim alınıp alınmadığını kontrol edin.',
  ),
  unconfirmed(
    'Paket teslim alma işlemi doğrulanamadı. Güncel görev durumunu kontrol edin.',
  );

  const PickupQrIssue(this.message);
  final String message;

  bool get needsStatusRefresh => switch (this) {
    invalid || expired => false,
    _ => true,
  };

  static PickupQrIssue fromError(Object error) {
    if (error is! DioException) return unconfirmed;
    final data = error.response?.data;
    final message = data is Map ? data['detail'] : null;
    return switch (error.response?.statusCode) {
      400 || 404 => invalid,
      403 => forbidden,
      409 =>
        message is String && message.contains('başka bir teslimata ait')
            ? wrongDelivery
            : used,
      410 => expired,
      422 => changed,
      null => switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => timeout,
        _ => connection,
      },
      _ => unconfirmed,
    };
  }
}

enum PickupQrResult { waiting, verified, sessionExpired }

enum DropoffQrIssue {
  forbidden(
    'Bu teslimat için QR kodu oluşturma yetkiniz yok veya görev artık yolda değil.',
  ),
  changed('Görev durumu değişti. Teslimat bilgilerini kontrol edin.'),
  uncertain(
    'Yeni QR kodunun oluşturulup oluşturulmadığı doğrulanamadı. Önceki kod geçersiz olmuş olabilir. Bağlantınızı kontrol edip yeni bir kod oluşturabilirsiniz.',
  );

  const DropoffQrIssue(this.message);
  final String message;

  static DropoffQrIssue fromError(Object error) => switch (error) {
    DioException(response: Response(statusCode: 403)) => forbidden,
    DioException(response: Response(statusCode: 404 || 409 || 422)) => changed,
    _ => uncertain,
  };
}

class PickupQrState {
  const PickupQrState({
    this.deliveryId,
    this.busy = false,
    this.needsStatusCheck = false,
    this.issue,
    this.reissuing = false,
    this.reissueIssue,
    this._dropoffToken,
  });

  final int? deliveryId;
  final bool busy;
  final bool needsStatusCheck;
  final PickupQrIssue? issue;
  final bool reissuing;
  final DropoffQrIssue? reissueIssue;
  final String? _dropoffToken;
}

final _active = volunteerTasksProvider(VolunteerTaskFeed.active);

final pickupQrProvider = NotifierProvider<PickupQrController, PickupQrState>(
  PickupQrController.new,
);

final dropoffQrTokenProvider = Provider.autoDispose.family<String?, int>((
  ref,
  id,
) {
  final state = ref.watch(pickupQrProvider);
  if (state.deliveryId != id || state.busy || state.needsStatusCheck) {
    return null;
  }
  final active = ref.watch(_active);
  return !active.isLoading &&
          _statusOf(active.asData?.value, id) ==
              VolunteerDeliveryStatus.inTransit
      ? state._dropoffToken
      : null;
});

VolunteerDeliveryStatus? _statusOf(List<VolunteerTask>? tasks, int id) =>
    tasks?.where((task) => task.deliveryId == id).firstOrNull?.status;

class PickupQrController extends Notifier<PickupQrState> {
  @override
  PickupQrState build() {
    ref.watch(
      authControllerProvider.select(
        (auth) => auth.status == AuthStatus.authenticated ? auth.user : null,
      ),
    );
    ref.listen(_active, (_, next) {
      final id = state.deliveryId;
      if (id == null || state.busy || next.isLoading || next.asData == null) {
        return;
      }
      final status = _statusOf(next.asData!.value, id);
      if (status == null ||
          !status.isActive ||
          (state._dropoffToken != null &&
              !state.needsStatusCheck &&
              status != VolunteerDeliveryStatus.inTransit)) {
        state = const PickupQrState();
      }
    });
    return const PickupQrState();
  }

  Future<PickupQrResult> scan(int deliveryId, String token) async {
    final user = _volunteer;
    final session = ref.read(authRepositoryProvider).session;
    final active = ref.read(_active);
    if (user == null ||
        session == null ||
        state.busy ||
        ref.read(volunteerLeaveProvider).busy ||
        (state.deliveryId == deliveryId &&
            (state.issue != null ||
                state.needsStatusCheck ||
                state._dropoffToken != null)) ||
        active.isLoading ||
        _statusOf(active.asData?.value, deliveryId) !=
            VolunteerDeliveryStatus.preparing) {
      return PickupQrResult.waiting;
    }
    if (token.trim().runes.length < 16) {
      state = PickupQrState(
        deliveryId: deliveryId,
        issue: PickupQrIssue.invalid,
      );
      return PickupQrResult.waiting;
    }

    state = PickupQrState(deliveryId: deliveryId, busy: true);
    try {
      final response = await ref
          .read(workRepositoryProvider)
          .scanVolunteerPickup(deliveryId, token, session);
      if (!_sameSession(user)) return PickupQrResult.waiting;
      if (response.deliveryId != deliveryId) {
        return _verify(user, deliveryId, issue: PickupQrIssue.wrongDelivery);
      }
      return _verify(user, deliveryId, token: response.dropoffToken);
    } catch (error) {
      if (_expired(error, user)) return PickupQrResult.sessionExpired;
      if (!_sameSession(user)) return PickupQrResult.waiting;
      final issue = PickupQrIssue.fromError(error);
      if (issue.needsStatusRefresh) {
        return _verify(user, deliveryId, issue: issue);
      }
      state = PickupQrState(deliveryId: deliveryId, issue: issue);
      return PickupQrResult.waiting;
    }
  }

  Future<PickupQrResult> verify(int deliveryId) async {
    final user = _volunteer;
    if (user == null ||
        state.busy ||
        state.deliveryId != deliveryId ||
        !state.needsStatusCheck) {
      return PickupQrResult.waiting;
    }
    return _verify(
      user,
      deliveryId,
      token: state._dropoffToken,
      issue: state.issue,
    );
  }

  Future<bool> reissue(int deliveryId) async {
    final user = _volunteer;
    final repository = ref.read(authRepositoryProvider);
    final session = repository.session;
    final active = ref.read(_active);
    if (user == null ||
        session == null ||
        deliveryId < 1 ||
        state.busy ||
        ref.read(volunteerLeaveProvider).busy ||
        active.isLoading ||
        _statusOf(active.asData?.value, deliveryId) !=
            VolunteerDeliveryStatus.inTransit) {
      return false;
    }

    // The previous token may be revoked even if we never receive the response.
    state = PickupQrState(deliveryId: deliveryId, busy: true, reissuing: true);
    try {
      final token = await ref
          .read(workRepositoryProvider)
          .reissueVolunteerDropoff(deliveryId, session);
      if (!_sameSession(user) || !identical(repository.session, session)) {
        return false;
      }
      // Keep the token private until the active delivery status is confirmed.
      final current = ref.read(_active);
      final tasks = await (current.isLoading
          ? ref.read(_active.future)
          : ref.refresh(_active.future));
      if (!_sameSession(user) || !identical(repository.session, session)) {
        return false;
      }
      if (_statusOf(tasks, deliveryId) != VolunteerDeliveryStatus.inTransit) {
        state = const PickupQrState();
        return false;
      }
      state = PickupQrState(deliveryId: deliveryId, dropoffToken: token);
      return true;
    } catch (error) {
      if (_expired(error, user) ||
          !_sameSession(user) ||
          !identical(repository.session, session)) {
        return false;
      }
      ref.invalidate(_active);
      state = PickupQrState(
        deliveryId: deliveryId,
        reissueIssue: DropoffQrIssue.fromError(error),
      );
      return false;
    }
  }

  void restartScanner(int deliveryId) {
    if (state.deliveryId == deliveryId &&
        !state.busy &&
        !state.needsStatusCheck &&
        state._dropoffToken == null) {
      state = const PickupQrState();
    }
  }

  void clearDropoff(int deliveryId) {
    if (state.deliveryId == deliveryId && !state.busy) {
      state = const PickupQrState();
    }
  }

  Future<PickupQrResult> _verify(
    AuthUser user,
    int id, {
    String? token,
    PickupQrIssue? issue,
  }) async {
    state = PickupQrState(deliveryId: id, busy: true, issue: issue);
    ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.available));
    ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.history));
    try {
      final active = await ref.refresh(_active.future);
      if (!_sameSession(user)) return PickupQrResult.waiting;
      final status = _statusOf(active, id);
      if (status == VolunteerDeliveryStatus.inTransit && token != null) {
        state = PickupQrState(deliveryId: id, dropoffToken: token);
        return PickupQrResult.verified;
      }
      final stillPreparing = status == VolunteerDeliveryStatus.preparing;
      state = PickupQrState(
        deliveryId: id,
        dropoffToken: stillPreparing ? token : null,
        needsStatusCheck: stillPreparing && token != null,
        issue: issue ?? PickupQrIssue.unconfirmed,
      );
    } catch (error) {
      if (_expired(error, user)) return PickupQrResult.sessionExpired;
      if (_sameSession(user)) {
        state = PickupQrState(
          deliveryId: id,
          dropoffToken: token,
          needsStatusCheck: true,
          issue: issue ?? PickupQrIssue.unconfirmed,
        );
      }
    }
    return PickupQrResult.waiting;
  }

  bool _expired(Object error, AuthUser user) {
    if (!ref.mounted ||
        error is! DioException ||
        error.response?.statusCode != 401) {
      return false;
    }
    final current = ref.read(authControllerProvider).user;
    if (_sameSession(user)) state = const PickupQrState();
    return current == null || identical(current, user);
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
