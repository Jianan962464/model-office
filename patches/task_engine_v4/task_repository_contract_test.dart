import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/data/task_repository.dart';

void main() {
  group('TaskParticipantDraft contract', () {
    TaskParticipantDraft validDraft() => const TaskParticipantDraft(
      memberId: 'member-1', memberDisplayName: 'Research Model',
      providerType: 'openai-compatible', modelId: 'model-x',
      roleName: '研究员', roleDuty: '独立研究问题并给出证据',
      contextScope: '仅使用本任务明确授权的资料',
      outputFormat: '结论、证据、未知项',
      forbidden: '不得编造来源或代替用户决策',
      collaborationRules: '保留独立判断并标注分歧',
      credentialRef: 'api_key_api-1',
    );

    test('accepts a complete task-scoped role snapshot', () {
      expect(() => validDraft().validate(), returnsNormally);
    });

    test('rejects an incomplete role definition', () {
      final draft = validDraft();
      final incomplete = TaskParticipantDraft(
        memberId: draft.memberId, memberDisplayName: draft.memberDisplayName,
        providerType: draft.providerType, modelId: draft.modelId,
        roleName: draft.roleName, roleDuty: draft.roleDuty,
        contextScope: draft.contextScope, outputFormat: draft.outputFormat,
        forbidden: '', collaborationRules: draft.collaborationRules,
      );
      expect(() => incomplete.validate(), throwsArgumentError);
    });

    test('rejects an empty credential reference instead of storing a fake reference', () {
      final draft = TaskParticipantDraft(
        memberId: 'member-1', memberDisplayName: 'Research Model',
        providerType: 'openai-compatible', modelId: 'model-x',
        roleName: '研究员', roleDuty: '研究', contextScope: '授权资料',
        outputFormat: '证据', forbidden: '编造', collaborationRules: '独立判断',
        credentialRef: '',
      );
      expect(() => draft.validate(), throwsArgumentError);
    });
  });
}
