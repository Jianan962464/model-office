/// Builds the exact messages sent to one task participant.
///
/// Role data is read from the task's immutable role_snapshots row. This class
/// intentionally receives no chat history or file/session content: until a
/// Context Resolver exists, only the task prompt is authorized context.
class TaskPromptComposer {
  static const templateVersion = 'task-prompt-v1';

  static List<Map<String, dynamic>> compose({
    required String taskPrompt,
    required Map<String, Object?> roleSnapshot,
  }) {
    String field(String key) => (roleSnapshot[key] ?? '').toString().trim();
    final roleName = field('name');
    final duty = field('duty');
    final contextScope = field('context_scope');
    final outputFormat = field('output_format');
    final forbidden = field('forbidden');
    final collaborationRules = field('collaboration_rules');

    final requiredFields = <String, String>{
      '角色名称': roleName,
      '职责': duty,
      '上下文范围': contextScope,
      '产出格式': outputFormat,
      '禁止事项': forbidden,
      '协作规则': collaborationRules,
    };
    final missing = requiredFields.entries
        .where((entry) => entry.value.isEmpty)
        .map((entry) => entry.key)
        .toList();
    if (missing.isNotEmpty) {
      throw ArgumentError('任务角色快照缺少必填字段：${missing.join('、')}');
    }
    if (taskPrompt.trim().isEmpty) {
      throw ArgumentError('任务目标不能为空');
    }

    final systemPrompt = [
      '你是 Model Office 任务执行成员。请严格遵守以下任务级规则。',
      '',
      '【角色快照】',
      '角色名称：$roleName',
      '职责：$duty',
      '上下文范围：$contextScope',
      '产出格式：$outputFormat',
      '禁止事项：$forbidden',
      '协作规则：$collaborationRules',
      '',
      '【上下文授权边界】',
      '本次请求只授权使用用户在本任务中提供的任务目标及随请求明确提供的材料。',
      '角色中的“上下文范围”是本任务允许使用信息的限制，不代表你拥有访问其他会话、文件、账户或外部私有数据的权限。',
      '不得声称读取了未随请求提供的会话、文件或资料；如任务需要这些资料，应明确指出缺少授权上下文。',
      '',
      '【真实性与执行要求】',
      '区分已知事实、推断和未知信息；不得编造数据、来源、引用、工具调用或执行结果。',
      '严格遵循角色指定的产出格式；信息不足时明确说明限制，不得用猜测填补。',
    ].join('\n');

    return <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      {
        'role': 'user',
        'content': '【任务目标】\n${taskPrompt.trim()}',
      },
    ];
  }
}
