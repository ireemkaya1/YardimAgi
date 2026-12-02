import 'package:dio/dio.dart';

import '../../auth/domain/auth_user.dart';
import 'request_detail.dart';
import 'work_item.dart';
import 'request_creation.dart';

enum WorkFeed {
  openRequests('/requests/open', UserRole.attendant),
  myRequests('/requests/mine', UserRole.attendant),
  availableTasks('/tasks/available', UserRole.volunteer),
  myTasks('/tasks/mine', UserRole.volunteer);

  const WorkFeed(this.path, this.role);

  final String path;
  final UserRole role;
}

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

  Future<int> createRequest(RequestDraft draft) async {
    final response = await _api.post<Map<String, dynamic>>(
      '/requests',
      data: draft.toJson(),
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
}
