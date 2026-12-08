import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/delivery_confirmation_repository.dart';
import 'work_providers.dart';

// The final confirmation transport cannot bind the scanned code to the
// expected delivery yet. Leave the feature unavailable until it can.
final deliveryConfirmationRepositoryProvider =
    Provider<DeliveryConfirmationRepository?>((_) => null);

final deliveryConfirmationAttendantProvider = Provider<AuthUser?>((ref) {
  final auth = ref.watch(authControllerProvider);
  return auth.status == AuthStatus.authenticated &&
          auth.user?.role == UserRole.attendant
      ? auth.user
      : null;
});

final deliveryConfirmationTargetProvider = FutureProvider.autoDispose
    .family<DeliveryConfirmationTarget?, int>((ref, requestId) async {
      final user = ref.watch(deliveryConfirmationAttendantProvider);
      final repository = ref.watch(deliveryConfirmationRepositoryProvider);
      if (user == null || repository == null || requestId < 1) return null;
      final detail = ref.watch(requestDetailProvider(requestId));
      if (detail.isLoading || detail.hasError) return null;
      final request = detail.asData?.value;
      if (request == null || request.id != requestId) return null;
      final target = DeliveryConfirmationTarget.fromRequest(request);
      return target != null && await repository.canConfirm(target)
          ? target
          : null;
    }, retry: (_, _) => null);

final deliveryConfirmationProvider = NotifierProvider.autoDispose
    .family<
      DeliveryConfirmationController,
      AsyncValue<DeliveryConfirmationReceipt?>,
      int
    >(DeliveryConfirmationController.new);

class DeliveryConfirmationController
    extends Notifier<AsyncValue<DeliveryConfirmationReceipt?>> {
  DeliveryConfirmationController(this.requestId);

  final int requestId;

  @override
  AsyncValue<DeliveryConfirmationReceipt?> build() {
    ref.watch(deliveryConfirmationAttendantProvider);
    ref.watch(deliveryConfirmationRepositoryProvider);
    return const AsyncData(null);
  }

  Future<void> scan(
    DeliveryConfirmationTarget expected,
    String rawToken,
  ) async {
    final attendant = ref.read(deliveryConfirmationAttendantProvider);
    final repository = ref.read(deliveryConfirmationRepositoryProvider);
    final access = ref.read(deliveryConfirmationTargetProvider(requestId));
    final target = access.asData?.value;
    if (attendant == null ||
        repository == null ||
        access.isLoading ||
        target == null ||
        target.deliveryId != expected.deliveryId ||
        target.requestId != expected.requestId ||
        !state.hasValue ||
        state.isLoading ||
        state.hasError ||
        state.value != null) {
      return;
    }
    if (rawToken.trim().runes.length < 16) {
      state = AsyncError(
        DeliveryConfirmationIssue.invalidCode,
        StackTrace.empty,
      );
      return;
    }

    state = const AsyncLoading();
    try {
      final receipt = await repository.confirm(
        target: target,
        rawToken: rawToken,
      );
      if (!_sameSession(attendant, repository)) return;
      state =
          receipt.requestId == target.requestId &&
              receipt.deliveryId == target.deliveryId
          ? AsyncData(receipt)
          : AsyncError(
              DeliveryConfirmationIssue.wrongDelivery,
              StackTrace.empty,
            );
    } catch (error) {
      if (_sameSession(attendant, repository)) {
        final issue = error is DeliveryConfirmationIssue
            ? error
            : DeliveryConfirmationIssue.unverified;
        state = AsyncError(issue, StackTrace.empty);
      }
    }
  }

  void scanAgain() {
    if (state.error == DeliveryConfirmationIssue.invalidCode) {
      state = const AsyncData(null);
    }
  }

  bool _sameSession(
    AuthUser attendant,
    DeliveryConfirmationRepository repository,
  ) =>
      ref.mounted &&
      identical(ref.read(deliveryConfirmationAttendantProvider), attendant) &&
      identical(ref.read(deliveryConfirmationRepositoryProvider), repository);
}
