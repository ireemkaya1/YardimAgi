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
  const DeliveryConfirmationReceipt({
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
    if (id is! int || id < 1) {
      throw const FormatException('Invalid confirmation receipt');
    }
    return DeliveryConfirmationReceipt(
      requestId: requestId,
      deliveryId: id,
      localBlockNumber: switch (json['block_index']) {
        final int index when index >= 0 => index,
        _ => null,
      },
      blockHash: _optionalText(json['block_hash']),
      ethereumTransactionHash: _optionalText(json['tx_hash']),
      anchoring: switch (json['capa']) {
        'capalandi' => DeliveryAnchoringStatus.anchored,
        'atilamadi' => DeliveryAnchoringStatus.failed,
        'kapali' => DeliveryAnchoringStatus.disabled,
        _ => DeliveryAnchoringStatus.unavailable,
      },
    );
  }

  final int requestId;
  final int deliveryId;
  final int? localBlockNumber;
  final String? blockHash;
  final String? ethereumTransactionHash;
  final DeliveryAnchoringStatus anchoring;

  static String? _optionalText(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;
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
