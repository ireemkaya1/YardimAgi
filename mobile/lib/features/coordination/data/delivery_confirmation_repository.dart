import 'request_detail.dart';

class DeliveryConfirmationTarget {
  const DeliveryConfirmationTarget._(this.requestId, this.deliveryId);

  static DeliveryConfirmationTarget? fromRequest(RequestDetail detail) {
    final deliveryId = detail.deliveryId;
    if (detail.id < 1 ||
        deliveryId == null ||
        detail.status != RequestStatus.inTransit ||
        detail.deliveryStatus != RequestStatus.inTransit) {
      return null;
    }
    return DeliveryConfirmationTarget._(detail.id, deliveryId);
  }

  final int requestId;
  final int deliveryId;
}

enum DeliveryAnchoringStatus { anchored, failed, disabled, unavailable }

/// A positive physical delivery acknowledgment. Anchoring metadata is optional.
class DeliveryConfirmationReceipt {
  const DeliveryConfirmationReceipt({
    required this.requestId,
    required this.deliveryId,
    this.localBlockNumber,
    this.blockHash,
    this.ethereumTransactionHash,
    this.anchoring = DeliveryAnchoringStatus.unavailable,
  });

  final int requestId;
  final int deliveryId;
  final int? localBlockNumber;
  final String? blockHash;
  final String? ethereumTransactionHash;
  final DeliveryAnchoringStatus anchoring;
}

enum DeliveryConfirmationIssue {
  invalidCode('Geçersiz teslimat QR kodu. Gönüllünün gösterdiği kodu okutun.'),
  unauthorized('Bu teslimatı doğrulama yetkiniz yok.'),
  wrongDelivery(
    'Sunucu yanıtı açık teslimatla eşleşmiyor. Görev durumunu kontrol edin.',
  ),
  unverified(
    'Teslimat sonucu doğrulanamadı. Yeniden işlem yapmadan önce talebin durumunu kontrol edin.',
  );

  const DeliveryConfirmationIssue(this.message);
  final String message;
}

/// The implementation must use the current authenticated user's authority.
/// A success receipt is returned only after the physical delivery is recorded.
abstract interface class DeliveryConfirmationRepository {
  /// Requires affirmative server-backed authorization for this exact delivery.
  Future<bool> canConfirm(DeliveryConfirmationTarget target);

  Future<DeliveryConfirmationReceipt> confirm({
    required DeliveryConfirmationTarget target,
    required String rawToken,
  });
}
