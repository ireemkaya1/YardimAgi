import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/volunteer_task.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_leave_controller.dart';

void main() {
  test(
    'gönüllü yalnızca ASSIGNED ve PREPARING durumundaki teslimatı bırakabilir',
    () {
      expect(
        VolunteerDeliveryStatus.values.where(
          (status) => status.canVolunteerLeave,
        ),
        [VolunteerDeliveryStatus.assigned, VolunteerDeliveryStatus.preparing],
      );
    },
  );

  test('neden temizlendikten sonra en az üç Unicode karakter gerektirir', () {
    for (final reason in [null, '', '   ', 'çö ', '🛑a']) {
      expect(
        validateVolunteerLeaveReason(reason),
        isNotNull,
        reason: '$reason',
      );
    }
    expect(validateVolunteerLeaveReason('  Yol  '), isNull);
    expect(validateVolunteerLeaveReason('🛑🛑a'), isNull);
  });

  test(
    'kişisel iptal nedeni ve zamanı gerçek teslimat kaydından ayrıştırılır',
    () {
      final delivery = VolunteerTask.personal({
        'id': 724,
        'request_id': 24,
        'status': 'CANCELLED',
        'cancel_reason': 'Araç arızalandı',
        'cancelled_at': '2026-12-06T10:30:00+03:00',
      });
      expect(delivery.deliveryId, 724);
      expect(delivery.requestId, 24);
      expect(delivery.cancelReason, 'Araç arızalandı');
      expect(delivery.cancelledAt, DateTime.utc(2026, 12, 6, 7, 30));
    },
  );

  test(
    '401, 403 ve eski durum hataları ayrılır, zaman aşımı yeniden doğrulama ister',
    () {
      final options = RequestOptions(path: '/deliveries/724/cancel');
      for (final (status, issue) in [
        (401, VolunteerLeaveIssue.session),
        (403, VolunteerLeaveIssue.forbidden),
        (404, VolunteerLeaveIssue.stale),
        (409, VolunteerLeaveIssue.stale),
        (422, VolunteerLeaveIssue.stale),
      ]) {
        final error = DioException.badResponse(
          statusCode: status,
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: status),
        );
        expect(VolunteerLeaveIssue.fromError(error), issue);
      }
      expect(
        VolunteerLeaveIssue.fromError(
          DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          ),
        ),
        VolunteerLeaveIssue.timeout,
      );
      expect(VolunteerLeaveIssue.timeout.needsRefresh, isTrue);
    },
  );
}
