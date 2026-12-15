import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> availableTaskFixture(int id, String urgency) => {
  'request_id': id,
  'match_id': id + 100,
  'center_id': 9,
  'center_name': 'Kuzey Dayanışma Merkezi',
  'address': 'Güney Mahallesi',
  'urgency': urgency,
  'people_number': 8,
  'latitude': 36.2,
  'longitude': 36.16,
  'distance_km': 4.1,
  'items': [
    {
      'category_id': 1,
      'code': 'WATER',
      'name': 'Su',
      'unit': 'litre',
      'quantity': 5,
    },
    {
      'category_id': 2,
      'code': 'BLANKET',
      'name': 'Battaniye',
      'unit': 'adet',
      'quantity': 2,
    },
  ],
};

Map<String, dynamic> personalTaskFixture(
  int requestId,
  String status, {
  DateTime? deliveredAt,
}) => {
  ...availableTaskFixture(requestId, 'HIGH'),
  'id': requestId + 1000,
  'address': 'Kişisel görev teslimat adresi',
  'status': status,
  'assigned_at': '2026-03-08T08:10:00Z',
  'delivered_at': deliveredAt?.toIso8601String(),
};

class FakeYardimAgiApi implements HttpClientAdapter {
  FakeYardimAgiApi(this.token);

  final String token;
  bool rejectLogin = false;
  Completer<void>? pendingLogin;
  bool rejectProfile = false;
  int loginCount = 0;
  int profileCount = 0;
  String role = 'ATTENDANT';
  String profileName = 'Ayşe Yılmaz';
  String profileEmail = 'ornek@eposta.com';
  String profileCenter = 'Dayanışma Merkezi';
  bool centerless = false;
  final submissions = <Object?>[];
  Object creationResponse = {'request_id': 42};
  final feeds = <String, Object>{};
  final feedCalls = <String>[];
  final taskCalls = <String>[];
  final claimRequests = <int>[];
  FutureOr<Object> Function(RequestOptions)? onClaim;
  final leaveRequests = <(int, Object?)>[];
  FutureOr<Object> Function(RequestOptions)? onLeave;
  final pickupRequests = <Object?>[];
  FutureOr<Object> Function(RequestOptions)? onPickup;
  final reissueRequests = <(int, Object?)>[];
  FutureOr<Object> Function(RequestOptions)? onReissue;
  final deliveryQrRequests = <(String, Object?)>[];
  FutureOr<Object> Function(RequestOptions)? onDeliveryQrRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody json(int status, Object data) => ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

    if (options.path == '/auth/login') {
      loginCount++;
      expectSync(options.method, 'POST');
      expectSync(options.headers['Authorization'], isNull);
      expectSync(options.data, containsPair('email', profileEmail));
      if (pendingLogin case final pending?) await pending.future;
      return rejectLogin
          ? json(401, {'detail': 'Unauthorized'})
          : json(200, {
              'access_token': token,
              'token_type': 'bearer',
              'user_id': 1,
              'full_name': profileName,
              'role': role,
              'center_id': 2,
            });
    }
    expectSync(options.headers['Authorization'] == 'Bearer $token', isTrue);
    if (options.path == '/requests' && options.method == 'POST') {
      submissions.add(options.data);
      final fixture = creationResponse;
      final response = fixture is Future<Object> ? await fixture : fixture;
      return response is int ? json(response, {}) : json(200, response);
    }
    if (RegExp(r'^/tasks/\d+/claim$').hasMatch(options.path)) {
      expectSync(options.method, 'POST');
      expectSync(options.data, isNull);
      claimRequests.add(int.parse(options.uri.pathSegments[1]));
      final callback = onClaim;
      if (callback == null) throw StateError('Unexpected claim');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (RegExp(r'^/deliveries/\d+/cancel$').hasMatch(options.path)) {
      expectSync(options.method, 'POST');
      leaveRequests.add((int.parse(options.uri.pathSegments[1]), options.data));
      final callback = onLeave;
      if (callback == null) throw StateError('Unexpected leave');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (options.path == '/deliveries/scan-pickup') {
      expectSync(options.method, 'POST');
      pickupRequests.add(options.data);
      final callback = onPickup;
      if (callback == null) throw StateError('Unexpected pickup');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (RegExp(r'^/deliveries/\d+/reissue-token$').hasMatch(options.path)) {
      expectSync(options.method, 'POST');
      expectSync(options.data, isNull);
      reissueRequests.add((
        int.parse(options.uri.pathSegments[1]),
        options.data,
      ));
      final callback = onReissue;
      if (callback == null) throw StateError('Unexpected QR reissue');
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    if (const {
      '/deliveries/inspect-token',
      '/deliveries/confirm',
    }.contains(options.path)) {
      expectSync(options.method, 'POST');
      deliveryQrRequests.add((options.path, options.data));
      final callback = onDeliveryQrRequest;
      if (callback == null) {
        throw StateError('Unexpected delivery confirmation request');
      }
      return switch (await callback(options)) {
        DioException error => throw error,
        (int status, String detail) => json(status, {'detail': detail}),
        final response => json(200, response),
      };
    }
    expectSync(options.method, 'GET');
    if (options.path != '/auth/me') {
      feedCalls.add(options.path);
      final path =
          options.path == '/tasks/mine' &&
              options.queryParameters['active_only'] == false
          ? '/tasks/mine?active_only=false'
          : options.path;
      if (path.startsWith('/tasks/')) taskCalls.add(path);
      final fixture = feeds[path] ?? [];
      final response = fixture is Future<Object> ? await fixture : fixture;
      return response is int
          ? json(response, {'detail': 'Test error'})
          : json(200, response);
    }
    profileCount++;
    return rejectProfile
        ? json(401, {'detail': 'Unauthorized'})
        : json(200, {
            'id': 1,
            'full_name': profileName,
            'email': profileEmail,
            'role': role,
            if (!centerless) ...{'center_id': 2, 'center_name': profileCenter},
          });
  }

  @override
  void close({bool force = false}) {}
}
