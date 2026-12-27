import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/services/task_prompt_composer.dart';

void main() {
  const role = <String, Object?>{
    'name': '研究员',
    'duty': '独立研究指定问题，并核验关键证据。',
    'context_scope': '仅使用本任务目标和明确提供的材料。',
    'output_format': '结论、证据、限制、未知项。',
    'forbidden': '不得编造数据、来源或引用。',
    'collaboration_rules': '保持独立判断，明确标注分歧。',
  };

  test('injects every frozen role field and task objective', () {
    final messages = TaskPromptComposer.compose(
      taskPrompt: '比较两种方案',
      roleSnapshot: role,
    );
    expect(messages, hasLength(2));
    expect(messages[0]['role'], 'system');
    final system = messages[0]['content'] as String;
    for (final value in role.values) {
      expect(system, contains(value));
    }
    expect(messages[1]['role'], 'user');
    expect(messages[1]['content'], contains('比较两种方案'));
  });

  test('preserves special characters without changing role boundaries', () {
    final specialRole = <String, Object?>{
      ...role,
      'duty': '分析 A/B、C&D；保留引号「」和换行\n第二行。',
    };
    final messages = TaskPromptComposer.compose(
      taskPrompt: '目标包含 <tag>、{json} 与 "quotes"',
      roleSnapshot: specialRole,
    );
    expect(messages[0]['content'], contains(specialRole['duty']));
    expect(messages[1]['content'], contains('<tag>、{json}'));
  });

  test('rejects incomplete role snapshots and empty task prompts', () {
    expect(
      () => TaskPromptComposer.compose(taskPrompt: '目标', roleSnapshot: {
        ...role,
        'forbidden': '',
      }),
      throwsArgumentError,
    );
    expect(
      () => TaskPromptComposer.compose(taskPrompt: ' ', roleSnapshot: role),
      throwsArgumentError,
    );
  });

  test('explicitly prevents unauthorized session and file context assumptions', () {
    final messages = TaskPromptComposer.compose(
      taskPrompt: '只分析本任务提供的材料',
      roleSnapshot: role,
    );
    final system = messages[0]['content'] as String;
    expect(system, contains('不代表你拥有访问其他会话、文件'));
    expect(system, contains('不得声称读取了未随请求提供'));
  });
}
