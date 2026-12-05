import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/coordination/data/volunteer_task.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_claim_controller.dart';

void main() {
  test('stok, aktif görev, eşleşme ve kayıp talep hataları ayrılır', () {
    final request = RequestOptions(path: '/tasks/14/claim');
    for (final (status, detail, expected) in [
      (
        409,
        'Stok yetersiz: Su (kullanılabilir 3, istenen 5)',
        VolunteerClaimIssue.stock,
      ),
      (
        409,
        'Merkezde talebin bazı kategorileri için stok kaydı yok; yeniden eşleştirin',
        VolunteerClaimIssue.stock,
      ),
      (
        409,
        'Gönüllünün tamamlanmamış bir görevi var',
        VolunteerClaimIssue.active,
      ),
      (409, 'Talebin aktif eşleşmesi yok', VolunteerClaimIssue.unavailable),
      (
        409,
        'Görev üstlenilemez: talep CANCELLED durumunda',
        VolunteerClaimIssue.unavailable,
      ),
      (
        409,
        'Görev üstlenilemez: talep ASSIGNED durumunda',
        VolunteerClaimIssue.conflict,
      ),
      (404, 'Talep bulunamadı (id=14)', VolunteerClaimIssue.unavailable),
    ]) {
      final response = Response(
        requestOptions: request,
        statusCode: status,
        data: {'code': 'YA$status', 'detail': detail},
      );
      expect(
        VolunteerClaimIssue.fromError(
          DioException.badResponse(
            statusCode: status,
            requestOptions: request,
            response: response,
          ),
        ),
        expected,
      );
      expect(expected.refreshRequired, isTrue);
      expect(expected.uncertain, isFalse);
    }
  });

  test('merkez ve eşleşme kimlikleri birbirinden ayrıdır', () {
    final task = VolunteerTask.available({
      'request_id': 14,
      'match_id': 75,
      'center_id': 8,
    });
    final center = VolunteerPickupCenter.fromJson({
      'id': 8,
      'name': 'Yardım merkezi',
      'address': null,
      'latitude': 38,
      'longitude': 27.4,
    });
    expect(task.requestId, 14);
    expect(task.deliveryId, isNull);
    expect(task.centerId, center.id);
    expect(center.address, isNull);
    expect(center.latitude, 38);
    expect(center.longitude, 27.4);
  });
}
