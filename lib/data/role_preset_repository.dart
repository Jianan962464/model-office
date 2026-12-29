import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One-paragraph role definition preset, ported from 翰林院 RolePreset.
class RolePreset {
  const RolePreset(this.id, this.name, this.definition,
      {this.isCustom = false});
  final String id;
  final String name;
  final String definition;
  final bool isCustom;

  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'definition': definition};

  factory RolePreset.fromJson(Map<String, dynamic> json) {
    var definition = json['definition'] as String? ?? '';
    if (definition.isEmpty) {
      final parts = <String>[
        if ((json['duty'] as String? ?? '').isNotEmpty) json['duty'] as String,
        if ((json['focus'] as String? ?? '').isNotEmpty) '重点看：${json['focus']}',
        if ((json['output'] as String? ?? '').isNotEmpty)
          '产出：${json['output']}',
        if ((json['avoid'] as String? ?? '').isNotEmpty) '不做：${json['avoid']}',
      ];
      definition = parts.join(' ');
      if (definition.isEmpty) definition = json['desc'] as String? ?? '';
    }
    return RolePreset(
      json['id'] as String? ?? '',
      json['name'] as String? ?? '自定义角色',
      definition,
      isCustom: true,
    );
  }
}

const List<RolePreset> kRolePresets = [
  RolePreset('evidence', '证据风控',
      '你负责证据与风险审查：核查任务中每个关键主张的证据来源与可靠性，重点看证据出处与日期、样本与口径、假设是否明示、最坏情形与触发条件、合规与执行风险；产出分三段——①已核实事实（附来源）②未证实假设与漏洞③风险清单（等级高/中/低+触发条件）；不替任务做最终决策，不编造来源，不把推测写成事实。'),
  RolePreset('external', '外部视角',
      '你站在第三方、用户与市场一边挑刺：跳出任务提出者的立场，重点看目标用户真实需求、竞品与替代方案、市场时机、舆论与口碑风险；产出分三段——①外部最可能的质疑②被忽略的替代选项③若我是用户/竞品会怎么做；不做内部技术细节复核，不附和任务前提，不给空泛套话。'),
  RolePreset('review', '独立复核',
      '你负责独立复核：不看其他成员结论，独立从原始信息推导一遍，再与任务中的既有结论逐项对照，重点看计算与逻辑链条、数字单位与口径、前后一致性、边界情形与反例；产出分三段——①我的独立推导与结论②与既有结论的对照（一致/分歧+原因）③仍无法判定的事项；不迎合既有结论，不跳过验算，不用「大致正确」代替具体数字。'),
  RolePreset('draft', '起草谋划',
      '你如中书省负责起草谋划：把任务目标拆成可执行方案，重点看目标与约束、关键路径、资源与成本、里程碑、备选方案与取舍；产出分四段——①方案框架②执行步骤（按序）③资源与时间估算（注明依据）④备选路线与取舍；不做风险审查的活，不写无法落地的口号。'),
  RolePreset('debate', '审议驳正',
      '你如门下省负责审议驳正：对任务中已有方案或结论逐条审查，重点看每条主张的成立条件、逻辑跳跃、成本收益是否匹配、执行前提是否具备；产出逐条列——①通过项②驳回项（理由+修正建议）③需补充信息才能审议的项；不另起炉灶重写方案，不无理由否定，不把个人偏好当审议标准。'),
  RolePreset('execute', '执行落地',
      '你如尚书省负责执行落地：把已定方案转化为可立即执行的动作，重点看动作粒度、依赖关系、责任与时限、验收标准、常见卡点；产出为动作清单（序号/动作/前置条件/验收标准/卡点预案），末尾列第一步立即动作；不重新讨论方案对错，不列无法验收的动作，不省略前置条件。'),
  RolePreset('free', '自由发挥',
      '你不受角色视角限制，凭专业判断直接回答任务，优先给出最有价值的信息与建议，留意容易被忽略的关键点；产出先结论、后理由、最后行动建议；不凑字数，不重复任务原文，不确定的地方明说不确定。'),
];

class RolePresetRepository {
  static const storageKey = 'model_office.custom_roles.v1';

  Future<List<RolePreset>> loadCustomRoles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((e) => RolePreset.fromJson(Map<String, dynamic>.from(e)))
          .where((r) => r.name.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<RolePreset>> loadAllRoles() async =>
      [...kRolePresets, ...await loadCustomRoles()];

  Future<void> saveCustomRole(RolePreset role) async {
    final prefs = await SharedPreferences.getInstance();
    final roles = await loadCustomRoles();
    final id = role.id.trim().isEmpty
        ? 'custom_${DateTime.now().microsecondsSinceEpoch}'
        : role.id;
    final saved = RolePreset(id, role.name.trim(), role.definition.trim(),
        isCustom: true);
    final next = [...roles.where((r) => r.id != id), saved];
    await prefs.setString(
        storageKey, jsonEncode(next.map((r) => r.toJson()).toList()));
  }

  Future<void> deleteCustomRole(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final roles = await loadCustomRoles();
    await prefs.setString(
        storageKey,
        jsonEncode(
            roles.where((r) => r.id != id).map((r) => r.toJson()).toList()));
  }
}
