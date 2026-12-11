import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import 'delivery_token_inspection.dart';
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

  static DeliveryConfirmationTarget? fromInspection(
    DeliveryTokenInspection inspection,
  ) {
    final requestId = inspection.requestId;
    final deliveryId = inspection.deliveryId;
    if (requestId == null ||
        deliveryId == null ||
        inspection.isUsable != true ||
        inspection.problem != null ||
        inspection.purpose != DeliveryQrPurpose.dropoff ||
        inspection.deliveryStatus != RequestStatus.inTransit) {
      return null;
    }
    return DeliveryConfirmationTarget._(requestId, deliveryId);
  }

  final int requestId;
  final int deliveryId;

  bool matches(DeliveryConfirmationTarget? other) =>
      other?.requestId == requestId && other?.deliveryId == deliveryId;
}

enum DeliveryAnchoringStatus { anchored, failed, disabled, unavailable }

/// A positive physical delivery acknowledgment. Anchoring metadata is optional.
class DeliveryConfirmationReceipt {
  const DeliveryConfirmationReceipt._({
    required this.requestId,
    required this.deliveryId,
    this.localBlockNumber,
    this.blockHash,
    this.ethereumTransactionHash,
    this.anchoring = DeliveryAnchoringStatus.unavailable,
  });

  factory DeliveryConfirmationReceipt.fromJson(
    Map<String, dynamic> json, {
    required int requestId,
  }) {
    final id = json['delivery_id'];
    if (id is! int || id < 1 || requestId < 1) {
      throw const FormatException('Invalid confirmation receipt');
    }

    final blockHash = _hash(json['block_hash'], _localHashFormat);
    final txHash = _hash(json['tx_hash'], _transactionHashFormat);
    final blockNumber = switch (json['block_index']) {
      final int index when index > 0 => index,
      _ => null,
    };
    final inconsistentBlock =
        (json['block_hash'] != null && blockHash == null) ||
        (json['block_index'] != null &&
            (blockNumber == null || blockHash == null));

    // This describes the server's acknowledgment. It is not a chain lookup.
    final anchoring = inconsistentBlock
        ? DeliveryAnchoringStatus.unavailable
        : switch (json['capa']) {
            'capalandi' when blockNumber != null && txHash != null =>
              DeliveryAnchoringStatus.anchored,
            'atilamadi' when json['tx_hash'] == null =>
              DeliveryAnchoringStatus.failed,
            'kapali'
                when json['block_index'] == null && json['tx_hash'] == null =>
              DeliveryAnchoringStatus.disabled,
            _ => DeliveryAnchoringStatus.unavailable,
          };
    return DeliveryConfirmationReceipt._(
      requestId: requestId,
      deliveryId: id,
      localBlockNumber: blockHash == null ? null : blockNumber,
      blockHash: blockHash,
      ethereumTransactionHash: anchoring == DeliveryAnchoringStatus.anchored
          ? txHash
          : null,
      anchoring: anchoring,
    );
  }

  final int requestId;
  final int deliveryId;
  final int? localBlockNumber;
  final String? blockHash;
  final String? ethereumTransactionHash;
  final DeliveryAnchoringStatus anchoring;

  bool get hasLocalBlock => localBlockNumber != null && blockHash != null;

  static final _localHashFormat = RegExp(r'^[0-9a-f]{64}$');
  static final _transactionHashFormat = RegExp(r'^0x[0-9a-fA-F]{64}$');

  static String? _hash(Object? value, RegExp format) {
    final text = value is String ? value.trim() : null;
    return text != null && format.hasMatch(text) ? text : null;
  }
}

enum DeliveryConfirmationIssue {
  invalidCode('Geçersiz teslimat QR kodu. Gönüllünün gösterdiği kodu okutun.'),
  expired('QR kodunun geçerlilik süresi dolmuş. Yeni QR kodu isteyin.'),
  used('Bu QR kodu daha önce kullanılmış.'),
  revoked('Bu QR kodu iptal edilmiş. Güncel QR kodunu isteyin.'),
  wrongPurpose(
    'Bu paket teslim alma kodu. Gönüllünün teslimat QR kodunu okutun.',
  ),
  unauthorized('Bu teslimatı doğrulama yetkiniz yok.'),
  sessionExpired('Oturumunuz sona erdi. Yeniden giriş yapın.'),
  wrongDelivery('QR kodu veya sunucu yanıtı açık teslimatla eşleşmiyor.'),
  conflict(
    'Teslimat başka bir işlem nedeniyle değişmiş olabilir. Güncel durumu kontrol edin.',
  ),
  invalidStatus('İstek geçersiz veya teslimat bu aşamada doğrulanamıyor.'),
  network('Bağlantı kurulamadı. Bağlantınızı kontrol edip tekrar deneyin.'),
  timeout('QR incelemesi zaman aşımına uğradı. Tekrar deneyin.'),
  invalidResponse('QR inceleme yanıtı geçersiz. Tekrar deneyin.'),
  unverified(
    'Teslimat sonucu doğrulanamadı. Yeniden işlem yapmadan önce talebin durumunu kontrol edin.',
  );

  const DeliveryConfirmationIssue(this.message);
  final String message;
}

abstract interface class DeliveryConfirmationRepository {
  Future<DeliveryTokenInspection> inspect(String rawToken);

  /// Returns a receipt after physical delivery is recorded.
  Future<DeliveryConfirmationReceipt> confirm({
    required DeliveryConfirmationTarget target,
    required String rawToken,
  });
}

class DioDeliveryConfirmationRepository
    implements DeliveryConfirmationRepository {
  DioDeliveryConfirmationRepository(this._api, this._session);

  final Dio _api;
  final ApiSession _session;

  @override
  Future<DeliveryTokenInspection> inspect(String rawToken) async {
    final data = await _post('/deliveries/inspect-token', {'token': rawToken});
    return DeliveryTokenInspection.fromJson(data);
  }

  @override
  Future<DeliveryConfirmationReceipt> confirm({
    required DeliveryConfirmationTarget target,
    required String rawToken,
  }) async {
    final data = await _post('/deliveries/confirm', {
      'token': rawToken,
      'delivery_id': target.deliveryId,
    });
    return DeliveryConfirmationReceipt.fromJson(
      data,
      requestId: target.requestId,
    );
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object> body,
  ) async {
    final response = await _api.post<Map<String, dynamic>>(
      path,
      data: body,
      options: Options(extra: {expectedApiSession: _session}),
    );
    return response.data ??
        (throw const FormatException('Missing delivery response'));
  }
}
