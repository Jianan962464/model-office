class TaskContextItem {
  const TaskContextItem({
    required this.id,
    required this.kind,
    required this.content,
    this.sourceMemberId,
  });

  final String id;
  final String kind;
  final String content;
  final String? sourceMemberId;
}

class TaskContextResolver {
  static const scopes = <String, String>{
    'task_only': '仅任务目标',
    'task_and_shared_sources': '任务目标与共享资料',
    'task_and_peer_claims': '任务目标、共享资料与成员主张',
    'task_and_verified_outputs': '任务目标、共享资料与已核查产出',
    'task_and_all_role_outputs': '任务目标与全部角色产出',
  };

  static List<TaskContextItem> resolve({
    required String scope,
    required List<TaskContextItem> available,
  }) {
    // 'web_search' is user-opted-in per task, so it reaches every role
    // regardless of context scope.
    final allowedKinds = switch (scope) {
      'task_only' => const {'task_goal', 'web_search'},
      'task_and_shared_sources' => const {
          'task_goal',
          'shared_source',
          'web_search'
        },
      'task_and_peer_claims' => const {
          'task_goal',
          'shared_source',
          'peer_claim',
          'web_search'
        },
      'task_and_verified_outputs' => const {
          'task_goal',
          'shared_source',
          'verified_output',
          'web_search'
        },
      'task_and_all_role_outputs' => const {
          'task_goal',
          'shared_source',
          'peer_claim',
          'verified_output',
          'role_output',
          'web_search'
        },
      _ => const {'task_goal', 'web_search'},
    };
    return available
        .where((item) => allowedKinds.contains(item.kind))
        .toList(growable: false);
  }
}
