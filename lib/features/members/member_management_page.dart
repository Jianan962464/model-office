import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api/openai_compatible_client.dart';
import '../../core/theme/app_theme.dart';
import '../../data/api_profile_repository.dart';
import '../../data/conversation_repository.dart';
import '../../data/model_member_repository.dart';
import '../conversations/chat_page.dart';
import '../settings/settings_page.dart' show showRolePresetPicker;

/// Built-in vendor preset: official OpenAI-compatible Base URL plus an
/// optional default model. Selecting a preset fills URL, name (when empty)
/// and default model; the user only pastes the API Key to save. Fetching
/// models afterwards corrects the default if it is not in the fetched list.
class _VendorPreset {
  const _VendorPreset({required this.baseUrl, this.defaultModel});
  final String baseUrl;
  final String? defaultModel;
}

const _vendorPresets = <String, _VendorPreset>{
  'dl.new': _VendorPreset(
      baseUrl: 'https://api.dl.new/v1',
      defaultModel: 'deepseek/deepseek-v4.1-flash-1214'),
  'DeepSeek 官方': _VendorPreset(
      baseUrl: 'https://api.deepseek.com/v1', defaultModel: 'deepseek-chat'),
  'GLM 智谱': _VendorPreset(
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      defaultModel: 'glm-4-flash'),
  'Kimi 月之暗面': _VendorPreset(
      baseUrl: 'https://api.moonshot.cn/v1', defaultModel: 'moonshot-v1-8k'),
  'OpenRouter': _VendorPreset(
      baseUrl: 'https://openrouter.ai/api/v1', defaultModel: 'openrouter/free'),
  'Groq': _VendorPreset(
      baseUrl: 'https://api.groq.com/openai/v1',
      defaultModel: 'llama-3.3-70b-versatile'),
  'SiliconFlow 硅基流动': _VendorPreset(
      baseUrl: 'https://api.siliconflow.cn/v1',
      defaultModel: 'deepseek-ai/DeepSeek-V3'),
  'AMD Token Factory': _VendorPreset(
      baseUrl: 'https://developer.amd.com.cn/radeon/api/v1',
      defaultModel: 'Qwen3.8-27B'),
  'OpenAI': _VendorPreset(baseUrl: 'https://api.openai.com/v1'),
  '通义千问': _VendorPreset(
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1'),
};

/// Vendor option with no preset values; nothing is auto-filled.
const _customVendor = '自定义';

/// Vendor names saved by older versions, mapped to current preset names so
/// editing an old profile selects a valid dropdown item instead of erroring.
const _legacyVendorNames = <String, String>{
  '硅基流动': 'SiliconFlow 硅基流动',
  '智谱 AI': 'GLM 智谱',
  'DeepSeek': 'DeepSeek 官方',
  'OpenAI 兼容接口': _customVendor,
};

String _normalizeVendor(String vendor) {
  final normalized = _legacyVendorNames[vendor] ?? vendor;
  return _vendorPresets.containsKey(normalized) || normalized == _customVendor
      ? normalized
      : _customVendor;
}

class _ApiProfileDraft {
  const _ApiProfileDraft({required this.profile, required this.apiKey});
  final ApiProfileConfig profile;
  final String apiKey;
}

class MemberManagementPage extends StatefulWidget {
  const MemberManagementPage({super.key});
  @override
  State<MemberManagementPage> createState() => _MemberManagementPageState();
}

class _MemberManagementPageState extends State<MemberManagementPage> {
  final _repository = ApiProfileRepository();
  final _memberRepository = ModelMemberRepository();
  int _section = 0;
  bool _loadingProfiles = true;
  final List<ApiProfileConfig> _profiles = [];
  final List<ModelMemberConfig> _members = [];

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final results = await Future.wait(
        [_repository.loadProfiles(), _memberRepository.loadMembers()]);
    final profiles = results[0] as List<ApiProfileConfig>;
    final members = results[1] as List<ModelMemberConfig>;
    if (!mounted) return;
    setState(() {
      _profiles
        ..clear()
        ..addAll(profiles);
      _members
        ..clear()
        ..addAll(members);
      _loadingProfiles = false;
    });
  }

  Future<void> _addProfile() => _editProfile(null);

  Future<void> _editProfile(ApiProfileConfig? existing) async {
    final existingKey =
        existing == null ? null : await _repository.readApiKey(existing.id);
    if (!mounted) return;
    final result = await showModalBottomSheet<_ApiProfileDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _ApiProfileEditor(existing: existing, existingKey: existingKey),
    );
    if (result == null || !mounted) return;
    await _repository.saveProfile(result.profile, result.apiKey);
    await _loadProfiles();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('API 配置已保存，凭证已安全存储。')));
    }
  }

  Future<void> _addMember() => _editMember(null);

  /// Add and edit share one editor page with the same actions; editing
  /// only differs in starting values and keeping the member id, so the
  /// member's single chat and task history stay attached.
  Future<void> _editMember(ModelMemberConfig? existing) async {
    if (_profiles.isEmpty) {
      setState(() => _section = 1);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先添加并测试 API 配置，再创建模型成员。')));
      return;
    }
    final existingOverrideKey = existing != null && existing.hasApiKeyOverride
        ? await _repository.readMemberApiKey(existing.id)
        : null;
    if (!mounted) return;
    final result = await showModalBottomSheet<ModelMemberConfig>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MemberEditor(
          profiles: _profiles,
          repository: _repository,
          existing: existing,
          existingOverrideKey: existingOverrideKey),
    );
    if (result != null && mounted) {
      await _memberRepository.saveMember(result);
      // Rename takes effect everywhere at once: single-chat title,
      // group title, sender names.
      await ConversationRepository()
          .syncMemberNames({result.id: result.displayName});
      await _loadProfiles();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(existing == null ? '模型成员已添加。' : '模型成员已更新。')));
      }
    }
  }

  Future<void> _openChat(ModelMemberConfig member) async {
    final conversation = await ConversationRepository()
        .ensureSingleChat(memberId: member.id, memberName: member.displayName);
    if (!mounted) return;
    await Navigator.of(context).push(CupertinoPageRoute(
        builder: (_) => ChatPage(conversationId: conversation.id)));
  }

  Future<void> _toggleMember(ModelMemberConfig member, bool enabled) async {
    await _memberRepository.saveMember(member.copyWith(enabled: enabled));
    await _loadProfiles();
  }

  Future<void> _deleteProfile(ApiProfileConfig profile) async {
    if (_members.any((member) => member.apiProfileId == profile.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('该 API 配置仍被模型成员使用，请先删除相关成员。')));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('删除 API 配置「${profile.name}」？'),
        content: const Text('配置及其安全存储的 API Key 将被删除。此操作不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _repository.deleteProfile(profile.id);
    await _loadProfiles();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('API 配置及其安全凭证已删除。')));
    }
  }

  Future<void> _deleteMember(ModelMemberConfig member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('删除成员「${member.displayName}」？'),
        content:
            const Text('成员、其独立 API Key 与单聊历史将被删除，并从所有群聊中移除（群内历史保留署名）。此操作不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _repository.deleteMemberApiKey(member.id);
    await ConversationRepository().deleteForMember(member.id);
    await _memberRepository.deleteMember(member.id);
    if (mounted) {
      setState(() => _members.removeWhere((item) => item.id == member.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback action = _section == 1 ? _addProfile : _addMember;
    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
        elevation: 0,
        title: Text('成员管理',
            style: TextStyle(
                color: ink, fontSize: 20, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
              onPressed: action, icon: Icon(CupertinoIcons.plus, color: ink)),
          const SizedBox(width: 8)
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            pageHorizontalPadding, 8, pageHorizontalPadding, pageBottomPadding),
        children: [
          const GradientHeader(
            icon: CupertinoIcons.person_3,
            title: '模型协作空间',
            detail: '统一管理成员身份与模型连接。',
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
                child: _CountCard(
                    label: '模型成员',
                    value: _members.length.toString(),
                    icon: CupertinoIcons.person_2)),
            const SizedBox(width: 10),
            Expanded(
                child: _CountCard(
                    label: 'API 配置',
                    value: _profiles.length.toString(),
                    icon: CupertinoIcons.link)),
          ]),
          const SizedBox(height: 22),
          SegmentedControl(children: [
            SegmentedTab(
                label: '全部成员',
                selected: _section == 0,
                onTap: () => setState(() => _section = 0)),
            SegmentedTab(
                label: 'API 配置',
                selected: _section == 1,
                onTap: () => setState(() => _section = 1)),
            SegmentedTab(
                label: '模型管理',
                selected: _section == 2,
                onTap: () => setState(() => _section = 2)),
          ]),
          const SizedBox(height: 18),
          if (_loadingProfiles)
            const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()))
          else if (_section == 0) ...[
            SectionHeading(
              '模型成员',
              topPadding: 5,
              trailing: TextButton.icon(
                onPressed: _addMember,
                icon: const Icon(CupertinoIcons.plus, size: 15),
                label: const Text('添加成员'),
              ),
            ),
            Text('每位成员对应一个模型身份，并拥有独立的持续单聊入口。',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 14),
            if (_members.isEmpty)
              const EmptyState(
                  icon: CupertinoIcons.person_2,
                  title: '还没有模型成员',
                  detail: '先添加并测试 API 配置，再创建模型成员。')
            else
              ..._members.map((m) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _MemberCard(
                        member: m,
                        onChat: () => _openChat(m),
                        onEdit: () => _editMember(m),
                        onDelete: () => _deleteMember(m),
                        onToggle: (v) => _toggleMember(m, v)),
                  )),
            SectionHeading(
              'API 配置',
              topPadding: 5,
              trailing: TextButton.icon(
                onPressed: _addProfile,
                icon: const Icon(CupertinoIcons.plus, size: 15),
                label: const Text('添加配置'),
              ),
            ),
            Text('集中保存供应商连接信息，同一份凭证可以供多个成员共享。',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 14),
            if (_profiles.isEmpty)
              const EmptyState(
                  icon: CupertinoIcons.link,
                  title: '尚未配置 API',
                  detail: '一个 API 配置可以供多个模型成员共享。')
            else
              ..._profiles.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ProfileCard(
                      profile: p,
                      onTap: () => _editProfile(p),
                      onDelete: () => _deleteProfile(p)))),
          ] else if (_section == 1) ...[
            SectionHeading('API 配置',
                topPadding: 5,
                trailing: TextButton.icon(
                    onPressed: _addProfile,
                    icon: const Icon(CupertinoIcons.plus, size: 15),
                    label: const Text('添加配置'))),
            Text('供应商凭证集中管理，创建成员时可直接复用。',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 14),
            if (_profiles.isEmpty)
              const EmptyState(
                  icon: CupertinoIcons.link,
                  title: '还没有 API 配置',
                  detail: '添加供应商、Base URL 和 API Key，并先完成连接测试。')
            else
              ..._profiles.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ProfileCard(
                      profile: p,
                      onTap: () => _editProfile(p),
                      onDelete: () => _deleteProfile(p)))),
          ] else ...[
            SectionHeading('模型成员',
                topPadding: 5,
                trailing: TextButton.icon(
                    onPressed: _addMember,
                    icon: const Icon(CupertinoIcons.plus, size: 15),
                    label: const Text('添加成员'))),
            Text('成员继承共享 API 凭证；每个成员单独选择模型 ID。',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 14),
            if (_members.isEmpty)
              const EmptyState(
                  icon: CupertinoIcons.cube_box,
                  title: '还没有模型成员',
                  detail: '选择 API 配置、拉取当前凭证可访问的模型并完成调用测试。')
            else
              ..._members.map((m) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MemberCard(
                      member: m,
                      onChat: () => _openChat(m),
                      onEdit: () => _editMember(m),
                      onDelete: () => _deleteMember(m),
                      onToggle: (v) => _toggleMember(m, v)))),
          ],
        ],
      ),
    );
  }
}

class _ApiProfileEditor extends StatefulWidget {
  const _ApiProfileEditor({this.existing, this.existingKey});
  final ApiProfileConfig? existing;
  final String? existingKey;
  @override
  State<_ApiProfileEditor> createState() => _ApiProfileEditorState();
}

class _ApiProfileEditorState extends State<_ApiProfileEditor> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _key = TextEditingController();
  final _client = OpenAICompatibleClient();
  String _vendor = _customVendor;
  bool _testing = false;
  String? _testMessage;
  bool _testPassed = false;
  List<String> _fetchedModels = [];
  String? _defaultModel;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _name.text = existing.name;
      _vendor = _normalizeVendor(existing.vendor);
      _url.text = existing.baseUrl;
      _key.text = widget.existingKey ?? '';
      _fetchedModels = existing.availableModels;
      _defaultModel = existing.defaultModel;
      _testPassed = _fetchedModels.isNotEmpty;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _key.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _testConnection() async {
    if (_url.text.trim().isEmpty || _key.text.trim().isEmpty) {
      setState(() {
        _testMessage = '请先填写 Base URL 和 API Key。';
        _testPassed = false;
      });
      return;
    }
    setState(() {
      _testing = true;
      _testMessage = null;
      _testPassed = false;
    });
    try {
      final models = await _client.fetchModels(
          baseUrl: _url.text.trim(), apiKey: _key.text.trim());
      if (!mounted) return;
      setState(() {
        _testPassed = true;
        _fetchedModels = models.map((m) => m.id).toList();
        if (_defaultModel == null || !_fetchedModels.contains(_defaultModel)) {
          _defaultModel = _fetchedModels.isEmpty ? null : _fetchedModels.first;
        }
        _testMessage = '连接成功，拉取到 ${_fetchedModels.length} 个模型。';
      });
    } on ApiRequestFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _testPassed = false;
        _testMessage = error.message;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) => _EditorSheet(
        title: widget.existing == null ? '添加 API 配置' : '编辑 API 配置',
        subtitle:
            '选择预置供应商后填入 API Key 即可保存，也可先测试连接并拉取模型。API Key 明文输入、单独存入 Android 安全存储；清空 Key 保存即删除已存 Key。',
        saveLabel: '保存 API 配置',
        // A preset fills name, Base URL and default model, so filling only
        // the Key is enough to save; custom vendors still save after a
        // passed connection test (or when editing an existing profile).
        saveEnabled: _name.text.trim().isNotEmpty &&
            _url.text.trim().isNotEmpty &&
            (_testPassed ||
                widget.existing != null ||
                (_vendorPresets.containsKey(_vendor) &&
                    _key.text.trim().isNotEmpty)),
        onSave: () {
          final profile = ApiProfileConfig(
            id: widget.existing?.id ??
                DateTime.now().microsecondsSinceEpoch.toString(),
            name: _name.text.trim(),
            vendor: _vendor,
            baseUrl: _url.text.trim(),
            availableModels:
                _key.text.trim().isEmpty ? const [] : _fetchedModels,
            defaultModel: _key.text.trim().isEmpty ? null : _defaultModel,
          );
          Navigator.pop(context,
              _ApiProfileDraft(profile: profile, apiKey: _key.text.trim()));
        },
        children: [
          const FieldLabel('供应商类型'),
          DropdownButtonFormField<String>(
            initialValue: _vendor,
            decoration: appInputDecoration('选择供应商'),
            items: [..._vendorPresets.keys, _customVendor]
                .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                .toList(),
            onChanged: (v) => setState(() {
              _vendor = v ?? _vendor;
              final preset = _vendorPresets[_vendor];
              if (preset != null) {
                _url.text = preset.baseUrl;
                if (_name.text.trim().isEmpty) _name.text = _vendor;
                _defaultModel = preset.defaultModel;
                // Models fetched from the previous vendor no longer apply.
                _fetchedModels = [];
              }
              _testPassed = false;
              _testMessage = null;
            }),
          ),
          const SizedBox(height: 20),
          const FieldLabel('配置名称'),
          TextField(
              controller: _name,
              keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {}),
              decoration: appInputDecoration('例如：DeepSeek 主账号')),
          const SizedBox(height: 20),
          const FieldLabel('Base URL'),
          TextField(
              controller: _url,
              keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {
                    _testPassed = false;
                    _testMessage = null;
                  }),
              decoration: appInputDecoration('https://api.example.com/v1')),
          const SizedBox(height: 20),
          const FieldLabel('API Key'),
          TextField(
            controller: _key,
            keyboardType: TextInputType.text,
            onChanged: (_) => setState(() {
              _testPassed = false;
              _testMessage = null;
            }),
            decoration: appInputDecoration('粘贴 API Key').copyWith(
              suffixIcon: _key.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '删除 Key（保留供应商）',
                      onPressed: () => setState(() {
                            _key.clear();
                            _testPassed = false;
                            _fetchedModels = [];
                            _defaultModel = null;
                            _testMessage = null;
                          }),
                      icon: Icon(CupertinoIcons.trash,
                          size: 18, color: Color(0xFFD9534F))),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
              width: double.infinity,
              height: buttonHeight,
              child: OutlinedButton(
                onPressed: _testing ? null : _testConnection,
                child: _testing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('测试连接并拉取模型'),
              )),
          if (_testMessage != null) ...[
            const SizedBox(height: 10),
            _StatusLine(success: _testPassed, text: _testMessage!),
          ],
          if (_fetchedModels.isEmpty && _defaultModel != null) ...[
            const SizedBox(height: 14),
            Text('默认模型：$_defaultModel（测试连接拉取模型后可改选）',
                style: TextStyle(fontSize: 11, color: muted)),
          ],
          if (_fetchedModels.isNotEmpty) ...[
            const SizedBox(height: 20),
            FieldLabel('默认模型（共 ${_fetchedModels.length} 个，滑动选择）'),
            DropdownButtonFormField<String>(
              initialValue: _defaultModel,
              isExpanded: true,
              menuMaxHeight: 320,
              decoration: appInputDecoration('选择默认模型'),
              items: _fetchedModels
                  .map((m) => DropdownMenuItem(
                      value: m,
                      child: Text(m, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() => _defaultModel = v),
            ),
          ],
          const SizedBox(height: 10),
          Text('API Key 明文输入，普通系统键盘，支持剪切板粘贴。拉取到的模型随配置保存，添加成员时可直接选。',
              style: TextStyle(fontSize: 11, color: muted, height: 1.5)),
        ],
      );
}

class _MemberEditor extends StatefulWidget {
  const _MemberEditor(
      {required this.profiles,
      required this.repository,
      this.existing,
      this.existingOverrideKey});
  final List<ApiProfileConfig> profiles;
  final ApiProfileRepository repository;
  final ModelMemberConfig? existing;
  final String? existingOverrideKey;
  @override
  State<_MemberEditor> createState() => _MemberEditorState();
}

class _MemberEditorState extends State<_MemberEditor> {
  final _name = TextEditingController();
  final _roleDefinition = TextEditingController();
  final _model = TextEditingController();
  final _baseUrlOverride = TextEditingController();
  final _apiKeyOverride = TextEditingController();
  final _client = OpenAICompatibleClient();
  late final String _memberId;
  late String _profileId;
  List<ModelOption> _availableModels = [];
  bool _loadingModels = false;
  String? _status;

  ApiProfileConfig get _selectedProfile =>
      widget.profiles.firstWhere((p) => p.id == _profileId);

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _profileId = existing != null &&
            widget.profiles.any((p) => p.id == existing.apiProfileId)
        ? existing.apiProfileId
        : widget.profiles.first.id;
    _memberId =
        existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    _availableModels = _selectedProfile.availableModels
        .map((id) => ModelOption(id: id))
        .toList();
    _name.text = existing?.name ?? '';
    _roleDefinition.text = existing?.roleDefinition ?? '';
    _model.text = existing?.modelId ?? _selectedProfile.defaultModel ?? '';
    _baseUrlOverride.text = existing?.baseUrlOverride ?? '';
    _apiKeyOverride.text = widget.existingOverrideKey ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _roleDefinition.dispose();
    _model.dispose();
    _baseUrlOverride.dispose();
    _apiKeyOverride.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _fetchModels() async {
    setState(() {
      _loadingModels = true;
      _status = null;
    });
    try {
      final overrideKey = _apiKeyOverride.text.trim();
      final key = overrideKey.isNotEmpty
          ? overrideKey
          : await widget.repository.readApiKey(_profileId);
      final baseUrl = _baseUrlOverride.text.trim().isNotEmpty
          ? _baseUrlOverride.text.trim()
          : _selectedProfile.baseUrl;
      if (key == null || key.isEmpty) {
        throw const ApiRequestFailure(
            code: 'credential_missing',
            message: '未找到该配置的安全凭证，请重新保存 API 配置。',
            retryable: false);
      }
      final models = await _client.fetchModels(baseUrl: baseUrl, apiKey: key);
      if (!mounted) return;
      setState(() {
        _availableModels = models;
        _status = '已从当前 API Key 拉取到 ${models.length} 个可访问模型。';
      });
    } on ApiRequestFailure catch (error) {
      if (mounted) {
        setState(() {
          _status = error.message;
          _availableModels = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  Future<void> _saveMember() async {
    final overrideKey = _apiKeyOverride.text.trim();
    if (overrideKey.isNotEmpty) {
      await widget.repository.saveMemberApiKey(_memberId, overrideKey);
    } else if (widget.existing?.hasApiKeyOverride == true) {
      // Clearing the field deletes the stored override Key; the member
      // falls back to the shared profile credential.
      await widget.repository.deleteMemberApiKey(_memberId);
    }
    if (!mounted) return;
    Navigator.pop(
        context,
        ModelMemberConfig(
          id: _memberId,
          name: _name.text.trim(),
          modelId: _model.text.trim(),
          apiProfileId: _selectedProfile.id,
          apiProfileName: _selectedProfile.name,
          baseUrlOverride: _baseUrlOverride.text.trim().isEmpty
              ? null
              : _baseUrlOverride.text.trim(),
          hasApiKeyOverride: overrideKey.isNotEmpty,
          roleDefinition: _roleDefinition.text.trim(),
          enabled: widget.existing?.enabled ?? true,
        ));
  }

  @override
  Widget build(BuildContext context) => _EditorSheet(
        title: widget.existing == null ? '添加模型成员' : '编辑模型成员',
        subtitle: widget.existing == null
            ? '成员与 API 配置分离。拉取到模型、选好即可保存。'
            : '改完直接保存。清空独立 Key 保存即删除已存独立 Key。',
        saveLabel: widget.existing == null ? '保存模型成员' : '保存修改',
        // Custom name is optional (blank = model name is the identity);
        // saving only needs profile + model ID. Connectivity is tested
        // when the API profile is added, not per member.
        saveEnabled: _model.text.trim().isNotEmpty,
        onSave: _saveMember,
        children: [
          const FieldLabel('自定义名称（可选）'),
          TextField(
              controller: _name,
              keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {}),
              decoration: appInputDecoration('例如：001、研究员；留空显示模型名')),
          const SizedBox(height: 20),
          const FieldLabel('默认角色定义（可选）'),
          TextField(
              controller: _roleDefinition,
              keyboardType: TextInputType.multiline,
              minLines: 2,
              maxLines: 4,
              decoration: appInputDecoration(
                  '一段话人设/职责，如：你是严谨的审查员，先查证据再下结论。单聊生效，群聊/任务分配可覆盖')),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                final role = await showRolePresetPicker(context);
                if (role != null && mounted) {
                  setState(() => _roleDefinition.text = role.definition);
                }
              },
              icon: const Icon(CupertinoIcons.book, size: 15),
              label: const Text('从角色预置库选'),
            ),
          ),
          const SizedBox(height: 8),
          const FieldLabel('API 配置'),
          DropdownButtonFormField<String>(
            initialValue: _profileId,
            decoration: appInputDecoration('选择共享配置'),
            items: widget.profiles
                .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                .toList(),
            onChanged: (v) => setState(() {
              _profileId = v ?? _profileId;
              _availableModels = _selectedProfile.availableModels
                  .map((id) => ModelOption(id: id))
                  .toList();
              _model.text = _selectedProfile.defaultModel ?? '';
              _status = null;
            }),
          ),
          const SizedBox(height: 14),
          SizedBox(
              width: double.infinity,
              height: buttonHeight,
              child: OutlinedButton.icon(
                onPressed: _loadingModels ? null : _fetchModels,
                icon: _loadingModels
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(CupertinoIcons.arrow_down_circle, size: 17),
                label: const Text('拉取当前 Key 可用模型'),
              )),
          if (_availableModels.isNotEmpty) ...[
            const SizedBox(height: 12),
            FieldLabel('可用模型（共 ${_availableModels.length} 个，滑动选择）'),
            DropdownButtonFormField<String>(
              initialValue: _availableModels.any((m) => m.id == _model.text)
                  ? _model.text
                  : null,
              isExpanded: true,
              menuMaxHeight: 320,
              decoration: appInputDecoration('选择模型'),
              items: _availableModels
                  .map((model) => DropdownMenuItem(
                      value: model.id,
                      child: Text(model.id, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() {
                _model.text = v ?? '';
                _status = null;
              }),
            ),
          ],
          const SizedBox(height: 20),
          const FieldLabel('模型 ID（也可手动填写）'),
          TextField(
              controller: _model,
              keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {
                    _status = null;
                  }),
              decoration: appInputDecoration('例如：deepseek-chat')),
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            // Transparent Material so the tile's ListTile ink is not hidden
            // by the editor sheet's DecoratedBox background.
            child: Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 10),
                title: Text('高级设置（可选）',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
                subtitle: Text('为该成员单独覆盖 Base URL 或 API Key',
                    style: TextStyle(fontSize: 11, color: muted)),
                children: [
                  const FieldLabel('独立 Base URL'),
                  TextField(
                      controller: _baseUrlOverride,
                      keyboardType: TextInputType.text,
                      onChanged: (_) => setState(() {
                            _status = null;
                          }),
                      decoration: appInputDecoration('留空则继承 API 配置')),
                  const SizedBox(height: 14),
                  const FieldLabel('独立 API Key'),
                  TextField(
                      controller: _apiKeyOverride,
                      keyboardType: TextInputType.text,
                      onChanged: (_) => setState(() {
                            _status = null;
                          }),
                      decoration: appInputDecoration('留空则继承 API 配置').copyWith(
                          suffixIcon: _apiKeyOverride.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '删除 Key（保留供应商）',
                                  onPressed: () => setState(() {
                                        _apiKeyOverride.clear();
                                        _status = null;
                                      }),
                                  icon: Icon(CupertinoIcons.trash,
                                      size: 18, color: Color(0xFFD9534F))))),
                  const SizedBox(height: 8),
                  Text('独立 API Key 同样保存在 Android 安全存储中，不会写入普通成员资料。',
                      style:
                          TextStyle(fontSize: 11, color: muted, height: 1.5)),
                ],
              ),
            ),
          ),
          if (_status != null) ...[
            const SizedBox(height: 10),
            _StatusLine(success: _status!.startsWith('已从'), text: _status!),
          ],
        ],
      );
}

class _EditorSheet extends StatelessWidget {
  const _EditorSheet(
      {required this.title,
      required this.subtitle,
      required this.children,
      required this.onSave,
      this.saveLabel = '保存',
      this.saveEnabled = true});
  final String title, subtitle, saveLabel;
  final List<Widget> children;
  final VoidCallback onSave;
  final bool saveEnabled;
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Container(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
          padding: EdgeInsets.fromLTRB(
              20, 14, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
          decoration: BoxDecoration(
              color: canvas,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          child: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Center(
                    child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                            color: line,
                            borderRadius: BorderRadius.circular(4)))),
                const SizedBox(height: 25),
                Text(title,
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 8),
                Text(subtitle,
                    style: TextStyle(fontSize: 13, color: muted, height: 1.5)),
                const SizedBox(height: 28),
                ...children,
                const SizedBox(height: 24),
                SizedBox(
                    width: double.infinity,
                    height: buttonHeight,
                    child: FilledButton(
                        onPressed: saveEnabled ? onSave : null,
                        style: FilledButton.styleFrom(
                            backgroundColor: ink,
                            disabledBackgroundColor: const Color(0xFFB9C2D0),
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(buttonRadius))),
                        child: Text(saveLabel))),
              ])),
        ),
      );
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.success, required this.text});
  final bool success;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
            color: success
                ? (isDarkMode
                    ? const Color(0xFF1D3328)
                    : const Color(0xFFEAF6EF))
                : (isDarkMode
                    ? const Color(0xFF3A2226)
                    : const Color(0xFFFFF0EF)),
            borderRadius: BorderRadius.circular(buttonRadius)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(
              success
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.exclamationmark_circle_fill,
              size: 15,
              color:
                  success ? const Color(0xFF2F8A58) : const Color(0xFFC4514A)),
          const SizedBox(width: 8),
          Expanded(
              child: CopyableText(text,
                  style: TextStyle(
                      fontSize: 11,
                      height: 1.45,
                      color: success
                          ? const Color(0xFF276C48)
                          : const Color(0xFFB34A4A)))),
        ]),
      );
}

class _CountCard extends StatelessWidget {
  const _CountCard(
      {required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(cardRadius),
          border: Border.all(color: line),
          boxShadow: cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(
              icon: icon,
              size: 28,
              iconSize: 14,
              background: quietTint,
              foreground: muted),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontSize: 21, fontWeight: FontWeight.w700, color: ink))
        ]),
        const Spacer(),
        Text(label, style: TextStyle(fontSize: 11, color: muted)),
      ]));
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard(
      {required this.profile, required this.onTap, required this.onDelete});
  final ApiProfileConfig profile;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) => _InfoCard(
      icon: CupertinoIcons.link,
      title: profile.name,
      subtitle:
          '${profile.vendor} · ${profile.baseUrl}${profile.defaultModel == null ? '' : ' · 默认 ${profile.defaultModel}'}',
      onTap: onTap,
      onDelete: onDelete);
}

class _MemberCard extends StatelessWidget {
  const _MemberCard(
      {required this.member,
      required this.onChat,
      required this.onEdit,
      required this.onDelete,
      required this.onToggle});
  final ModelMemberConfig member;
  final VoidCallback onChat;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggle;
  @override
  Widget build(BuildContext context) {
    final overrides = [
      if (member.baseUrlOverride != null) '独立 URL',
      if (member.hasApiKeyOverride) '独立 Key'
    ].join(' · ');
    final detail =
        '${member.apiProfileName} · ${member.modelId}${overrides.isEmpty ? '' : ' · $overrides'}';
    return _InfoCard(
        icon: CupertinoIcons.cube_box,
        title: member.displayName,
        subtitle: detail,
        onTap: onEdit,
        actions: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
                color: quietTint, borderRadius: BorderRadius.circular(999)),
            child: Text(member.enabled ? '启用' : '已禁用',
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: member.enabled ? blue : muted)),
          ),
          IconButton(
              tooltip: '和 ${member.displayName} 单聊',
              onPressed: onChat,
              icon: const Icon(CupertinoIcons.chat_bubble_2,
                  size: 19, color: blue)),
          Switch.adaptive(
            value: member.enabled,
            onChanged: onToggle,
          ),
          IconButton(
              tooltip: '编辑成员',
              onPressed: onEdit,
              icon: Icon(CupertinoIcons.pencil, size: 17, color: muted)),
        ],
        onDelete: onDelete);
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(
      {required this.icon,
      required this.title,
      required this.subtitle,
      this.onTap,
      this.actions = const [],
      this.onDelete});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  final List<Widget> actions;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) => GestureDetector(
      onTap: onTap,
      child: Surface(
        padding: const EdgeInsets.all(15),
        child: Row(children: [
          IconBadge(icon: icon, size: 40, iconSize: 19),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 4),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: muted)),
              ])),
          ...actions,
          if (onDelete != null)
            IconButton(
                tooltip: '删除',
                onPressed: onDelete,
                icon: Icon(CupertinoIcons.trash, size: 17, color: muted)),
        ]),
      ));
}
