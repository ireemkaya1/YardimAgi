import 'package:dio/dio.dart';

import '../../auth/domain/auth_user.dart';
import 'work_item.dart';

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
