import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/delivery_confirmation_repository.dart';
import '../data/delivery_token_inspection.dart';
import '../data/request_detail.dart';
import '../data/work_repository.dart';
import 'work_providers.dart';

final deliveryConfirmationAttendantProvider = Provider<AuthUser?>((ref) {
  final auth = ref.watch(authControllerProvider);
  return auth.status == AuthStatus.authenticated &&
          auth.user?.role == UserRole.attendant
      ? auth.user
      : null;
});

final deliveryConfirmationRepositoryProvider =
    Provider<DeliveryConfirmationRepository?>((ref) {
      if (ref.watch(deliveryConfirmationAttendantProvider) == null) return null;
      final session = ref.watch(authRepositoryProvider).session;
      if (session == null) return null;
      return DioDeliveryConfirmationRepository(
        ref.watch(apiClientProvider),
        session,
      );
    });

final deliveryConfirmationTargetProvider = FutureProvider.autoDispose
    .family<DeliveryConfirmationTarget?, int>((ref, requestId) async {
      final user = ref.watch(deliveryConfirmationAttendantProvider);
      final repository = ref.watch(deliveryConfirmationRepositoryProvider);
      if (user == null || repository == null || requestId < 1) return null;
      final detail = ref.watch(requestDetailProvider(requestId));
      if (detail.isLoading || detail.hasError) return null;
      final request = detail.asData?.value;
      return request == null || request.id != requestId
          ? null
          : DeliveryConfirmationTarget.fromRequest(request);
    }, retry: (_, _) => null);

enum DeliveryConfirmationStage {
  ready,
  inspecting,
  preview,
  confirming,
  failed,
  completed,
}

class DeliveryConfirmationState {
  const DeliveryConfirmationState(
    this.stage, {
    this.inspection,
    this.issue,
    this.receipt,
    this.reviewRequestId,
  });

  final DeliveryConfirmationStage stage;
  final DeliveryTokenInspection? inspection;
  final DeliveryConfirmationIssue? issue;
  final DeliveryConfirmationReceipt? receipt;
  final int? reviewRequestId;

  bool get busy =>
      stage == DeliveryConfirmationStage.inspecting ||
      stage == DeliveryConfirmationStage.confirming;
}

final deliveryConfirmationProvider = NotifierProvider.autoDispose
    .family<DeliveryConfirmationController, DeliveryConfirmationState, int?>(
      DeliveryConfirmationController.new,
    );

class DeliveryConfirmationController
    extends Notifier<DeliveryConfirmationState> {
  DeliveryConfirmationController(this.requestId);

  final int? requestId;
  String? _token;

  @override
  DeliveryConfirmationState build() {
    ref.watch(deliveryConfirmationAttendantProvider);
    ref.watch(deliveryConfirmationRepositoryProvider);
    _token = null;
    ref.onDispose(() => _token = null);
    return const DeliveryConfirmationState(DeliveryConfirmationStage.ready);
  }

  Future<void> scan(
    DeliveryConfirmationTarget? expected,
    String rawToken,
  ) async {
    final attendant = ref.read(deliveryConfirmationAttendantProvider);
    final repository = ref.read(deliveryConfirmationRepositoryProvider);
    if (attendant == null ||
        repository == null ||
        state.stage != DeliveryConfirmationStage.ready ||
        !_allows(expected)) {
      return;
    }
    if (rawToken.trim().runes.length < 16) {
      _fail(DeliveryConfirmationIssue.invalidCode);
      return;
    }

    state = const DeliveryConfirmationState(
      DeliveryConfirmationStage.inspecting,
    );
    try {
      final inspection = await repository.inspect(rawToken);
      if (!_sameSession(attendant, repository)) return;
      final issue = _inspectionIssue(inspection);
      final inspectedTarget = DeliveryConfirmationTarget.fromInspection(
        inspection,
      );
      if (issue != null || inspectedTarget == null) {
        _fail(issue ?? DeliveryConfirmationIssue.invalidResponse);
        return;
      }
      if (!_allows(expected) ||
          (expected != null && !expected.matches(inspectedTarget))) {
        _fail(DeliveryConfirmationIssue.wrongDelivery);
        return;
      }
      _token = rawToken;
      state = DeliveryConfirmationState(
        DeliveryConfirmationStage.preview,
        inspection: inspection,
      );
    } catch (error) {
      if (_sameSession(attendant, repository)) _fail(_apiIssue(error));
    }
  }

  Future<void> confirm(DeliveryConfirmationTarget? expected) async {
    final attendant = ref.read(deliveryConfirmationAttendantProvider);
    final repository = ref.read(deliveryConfirmationRepositoryProvider);
    final inspection = state.inspection;
    final token = _token;
    if (attendant == null ||
        repository == null ||
        inspection == null ||
        token == null ||
        state.stage != DeliveryConfirmationStage.preview) {
      return;
    }
    final target = DeliveryConfirmationTarget.fromInspection(inspection);
    if (target == null ||
        !_allows(expected) ||
        (expected != null && !expected.matches(target))) {
      _fail(DeliveryConfirmationIssue.wrongDelivery);
      return;
    }

    _token = null;
    state = const DeliveryConfirmationState(
      DeliveryConfirmationStage.confirming,
    );
    try {
      final receipt = await repository.confirm(target: target, rawToken: token);
      if (!_sameSession(attendant, repository)) return;
      _refresh(target.requestId);
      if (receipt.requestId != target.requestId ||
          receipt.deliveryId != target.deliveryId) {
        _fail(
          DeliveryConfirmationIssue.wrongDelivery,
          reviewRequestId: target.requestId,
        );
        return;
      }
      state = DeliveryConfirmationState(
        DeliveryConfirmationStage.completed,
        receipt: receipt,
      );
    } catch (error) {
      if (!_sameSession(attendant, repository)) return;
      _refresh(target.requestId);
      _fail(
        _apiIssue(error, confirming: true),
        reviewRequestId: target.requestId,
      );
    }
  }

  void reset() {
    if (state.busy || state.reviewRequestId != null) return;
    _token = null;
    state = const DeliveryConfirmationState(DeliveryConfirmationStage.ready);
  }

  bool _allows(DeliveryConfirmationTarget? expected) {
    final id = requestId;
    if (id == null) return expected == null;
    final access = ref.read(deliveryConfirmationTargetProvider(id));
    return !access.isLoading && expected?.matches(access.asData?.value) == true;
  }

  void _refresh(int requestId) {
    ref.invalidate(requestDetailProvider(requestId));
    ref.invalidate(workFeedProvider(WorkFeed.openRequests));
    ref.invalidate(workFeedProvider(WorkFeed.myRequests));
  }

  void _fail(DeliveryConfirmationIssue issue, {int? reviewRequestId}) {
    _token = null;
    state = DeliveryConfirmationState(
      DeliveryConfirmationStage.failed,
      issue: issue,
      reviewRequestId: reviewRequestId,
    );
  }

  bool _sameSession(
    AuthUser attendant,
    DeliveryConfirmationRepository repository,
  ) =>
      ref.mounted &&
      identical(ref.read(deliveryConfirmationAttendantProvider), attendant) &&
      identical(ref.read(deliveryConfirmationRepositoryProvider), repository);
}

DeliveryConfirmationIssue? _inspectionIssue(
  DeliveryTokenInspection inspection,
) {
  return switch (inspection.problem) {
    DeliveryQrProblem.used => DeliveryConfirmationIssue.used,
    DeliveryQrProblem.revoked => DeliveryConfirmationIssue.revoked,
    DeliveryQrProblem.expired => DeliveryConfirmationIssue.expired,
    DeliveryQrProblem.unknown => DeliveryConfirmationIssue.invalidResponse,
    null when inspection.purpose == DeliveryQrPurpose.pickup =>
      DeliveryConfirmationIssue.wrongPurpose,
    null
        when inspection.deliveryStatus != null &&
            inspection.deliveryStatus != RequestStatus.inTransit =>
      DeliveryConfirmationIssue.invalidStatus,
    _ => null,
  };
}

DeliveryConfirmationIssue _apiIssue(Object error, {bool confirming = false}) {
  if (error is DeliveryConfirmationIssue) return error;
  final fallback = confirming
      ? DeliveryConfirmationIssue.unverified
      : DeliveryConfirmationIssue.invalidResponse;
  if (error is! DioException) return fallback;
  final body = error.response?.data;
  final detail = body is Map ? body['detail'] : null;
  return switch (error.response?.statusCode) {
    401 => DeliveryConfirmationIssue.sessionExpired,
    403 => DeliveryConfirmationIssue.unauthorized,
    404 => DeliveryConfirmationIssue.invalidCode,
    409
        when detail is String &&
            detail.startsWith('Bu QR başka bir teslimata ait') =>
      DeliveryConfirmationIssue.wrongDelivery,
    409 => DeliveryConfirmationIssue.conflict,
    410 => DeliveryConfirmationIssue.expired,
    422 => DeliveryConfirmationIssue.invalidStatus,
    _ when confirming => DeliveryConfirmationIssue.unverified,
    null => switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => DeliveryConfirmationIssue.timeout,
      _ => DeliveryConfirmationIssue.network,
    },
    _ => fallback,
  };
}
