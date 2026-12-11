import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../auth/domain/auth_user.dart';
import 'request_creation.dart';
import 'request_detail.dart';
import 'volunteer_task.dart';
import 'work_item.dart';

enum WorkFeed {
  openRequests('/requests/open', UserRole.attendant),
  myRequests('/requests/mine', UserRole.attendant);

  const WorkFeed(this.path, this.role);

  final String path;
  final UserRole role;
}

enum VolunteerTaskFeed { available, active, history }

class WorkRepository {
  const WorkRepository(this._api);

  final Dio _api;

  Future<List<AidCategory>> categories(CancelToken cancellation) async {
    final response = await _api.get<List<dynamic>>(
      '/categories',
      cancelToken: cancellation,
    );
    final categories = {
      for (final row in response.data!)
        (row as Map<String, dynamic>)['code'] as String: AidCategory.fromJson(
          row,
        ),
    };
    return categories.values.toList();
  }

  Future<int> createRequest(RequestDraft draft, ApiSession session) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/requests',
      data: draft.toJson(),
      options: Options(extra: {expectedApiSession: session}),
    );
    return response.data!['request_id'] as int;
  }

  Future<RequestDetail> requestDetail(int id, CancelToken cancellation) async {
    final response = await _api.get<Map<String, dynamic>>(
      '/requests/$id',
      cancelToken: cancellation,
    );
    return RequestDetail.fromJson(response.data!);
  }

  Future<List<WorkItem>> load(WorkFeed feed, CancelToken cancellation) async {
    final response = await _api.get<List<dynamic>>(
      feed.path,
      cancelToken: cancellation,
    );
    return [
      for (final row in response.data!)
        WorkItem.fromJson(row as Map<String, dynamic>),
    ];
  }

  Future<List<VolunteerTask>> volunteerTasks(
    VolunteerTaskFeed feed,
    CancelToken cancellation, {
    ApiSession? session,
  }) async {
    final available = feed == VolunteerTaskFeed.available;
    final response = await _api.get<List<dynamic>>(
      available ? '/tasks/available' : '/tasks/mine',
      queryParameters: available
          ? null
          : {'active_only': feed == VolunteerTaskFeed.active},
      cancelToken: cancellation,
      options: session == null
          ? null
          : Options(extra: {expectedApiSession: session}),
    );
    final parse = available ? VolunteerTask.available : VolunteerTask.personal;
    return [
      for (final row in response.data!) parse(row as Map<String, dynamic>),
    ];
  }

  Future<Map<int, VolunteerPickupCenter>> volunteerCenters(
    CancelToken cancellation,
  ) async {
    final response = await _api.get<List<dynamic>>(
      '/centers',
      cancelToken: cancellation,
    );
    return {
      for (final row in response.data!.cast<Map<String, dynamic>>())
        row['id'] as int: VolunteerPickupCenter.fromJson(row),
    };
  }

  Future<int> claimVolunteerTask(int requestId, ApiSession session) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/tasks/$requestId/claim',
      options: Options(extra: {expectedApiSession: session}),
    );
    final id = response.data?['delivery_id'];
    if (id is! int || id < 1) {
      throw const FormatException('Invalid delivery ID');
    }
    return id;
  }

  Future<void> leaveVolunteerDelivery(
    int deliveryId,
    String reason,
    ApiSession session,
  ) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/deliveries/$deliveryId/cancel',
      data: {'reason': reason},
      options: Options(extra: {expectedApiSession: session}),
    );
    if (response.data?['ok'] != true) {
      throw const FormatException('Cancellation not confirmed');
    }
  }

  Future<({int deliveryId, String dropoffToken})> scanVolunteerPickup(
    int deliveryId,
    String token,
    ApiSession session,
  ) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/deliveries/scan-pickup',
      data: {'delivery_id': deliveryId, 'token': token},
      options: Options(extra: {expectedApiSession: session}),
    );
    final id = response.data?['delivery_id'];
    final dropoff = response.data?['dropoff_token'];
    if (id is! int || id < 1 || dropoff is! String || dropoff.trim().isEmpty) {
      throw const FormatException('Invalid pickup response');
    }
    return (deliveryId: id, dropoffToken: dropoff);
  }

  Future<String> reissueVolunteerDropoff(
    int deliveryId,
    ApiSession session,
  ) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/deliveries/$deliveryId/reissue-token',
      options: Options(extra: {expectedApiSession: session}),
    );
    final data = response.data;
    final token = data?['token'];
    if (data?['purpose'] != 'DROPOFF' ||
        data?['delivery_status'] != 'IN_TRANSIT' ||
        token is! String ||
        token.trim().runes.length < 16) {
      throw const FormatException('Invalid dropoff reissue response');
    }
    return token;
  }
}
