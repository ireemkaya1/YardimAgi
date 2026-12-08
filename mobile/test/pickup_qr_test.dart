import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/core/network/api_client.dart';
import 'package:yardim_agi/features/coordination/data/work_repository.dart';
import 'package:yardim_agi/features/coordination/presentation/pickup_qr_controller.dart';

void main() {
  test('PICKUP isteği ham kodu ve gerçek teslimat kimliğini taşır', () async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'POST');
          expect(options.path, '/deliveries/scan-pickup');
          expect(options.data, {
            'delivery_id': 724,
            'token': '  synthetic_pickup_qr_token  ',
          });
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'delivery_id': 724,
                'dropoff_token': 'synthetic_dropoff_qr_token',
              },
            ),
          );
        },
      ),
    );
    final result = await WorkRepository(dio).scanVolunteerPickup(
      724,
      '  synthetic_pickup_qr_token  ',
      ApiSession('synthetic_auth_session'),
    );
    expect(result, (
      deliveryId: 724,
      dropoffToken: 'synthetic_dropoff_qr_token',
    ));
  });

  test('boş DROPOFF kodu başarılı yanıt olarak kabul edilmez', () async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'delivery_id': 724, 'dropoff_token': ''},
            ),
          );
        },
      ),
    );
    await expectLater(
      WorkRepository(dio).scanVolunteerPickup(
        724,
        'synthetic_pickup_qr_token',
        ApiSession('synthetic_auth_session'),
      ),
      throwsFormatException,
    );
  });

  test(
    'oturum değiştiyse bekleyen PICKUP isteği yeni hesapla gönderilmez',
    () async {
      final previous = ApiSession('previous_synthetic_session');
      final current = ApiSession('current_synthetic_session');
      final dio = createApiClient(
        currentSession: () => current,
        onUnauthorized: (_) async {},
      );
      addTearDown(dio.close);
      var dispatched = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            dispatched = true;
            handler.resolve(Response(requestOptions: options, statusCode: 200));
          },
        ),
      );
      await expectLater(
        WorkRepository(
          dio,
        ).scanVolunteerPickup(724, 'synthetic_pickup_qr_token', previous),
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(dispatched, isFalse);
    },
  );

  test('backend QR hataları güvenli Türkçe durumlara ayrılır', () {
    final options = RequestOptions(path: '/deliveries/scan-pickup');
    for (final (status, detail, expected) in [
      (403, 'bu paketi teslim almaya yetkiniz yok', PickupQrIssue.forbidden),
      (404, 'geçersiz QR kodu', PickupQrIssue.invalid),
      (409, 'Bu QR başka bir teslimata ait', PickupQrIssue.wrongDelivery),
      (409, 'Bu QR kodu daha önce kullanılmış', PickupQrIssue.used),
      (410, 'QR kodunun süresi dolmuş', PickupQrIssue.expired),
      (422, 'teslimat bu durumda okutulamaz', PickupQrIssue.changed),
      (500, 'sunucu ayrıntısı', PickupQrIssue.unconfirmed),
    ]) {
      final response = Response(
        requestOptions: options,
        statusCode: status,
        data: {'detail': detail},
      );
      expect(
        PickupQrIssue.fromError(
          DioException.badResponse(
            statusCode: status,
            requestOptions: options,
            response: response,
          ),
        ),
        expected,
      );
    }
    expect(
      PickupQrIssue.fromError(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
      PickupQrIssue.connection,
    );
    expect(
      PickupQrIssue.fromError(
        DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      ).needsStatusRefresh,
      isTrue,
    );
  });
}
