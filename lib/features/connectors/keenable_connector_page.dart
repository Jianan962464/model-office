import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/keenable_client.dart';
import '../../core/theme/app_theme.dart';
import '../../data/keenable_connector_repository.dart';

/// Keenable web-search connector: members search before replying in
/// groups/tasks that enable it. Queries are logged by the provider.
class KeenableConnectorPage extends StatefulWidget {
  const KeenableConnectorPage({super.key});
  @override
  State<KeenableConnectorPage> createState() => _KeenableConnectorPageState();
}

class _KeenableConnectorPageState extends State<KeenableConnectorPage> {
  final _repo = KeenableConnectorRepository();
  final _keyController = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  bool _hasKey = false;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final key = await _repo.readKey();
    if (key != null && key.isNotEmpty) {
      _keyController.text = key;
      _hasKey = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _saveAndTest() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _error = '先填入 Keenable Key。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      final results =
          await KeenableClient(apiKey: key).search('Keenable', maxResults: 1);
      await _repo.saveKey(key);
      if (!mounted) return;
      setState(() {
        _hasKey = true;
        _status = '连接成功，测试搜索返回 ${results.length} 条结果。'
            '到群聊输入栏点地球图标、或新建任务时打开「联网搜索」即可使用。';
      });
    } on KeenableFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '测试连接失败，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteKey() async {
    await _repo.deleteKey();
    if (!mounted) return;
    setState(() {
      _keyController.clear();
      _hasKey = false;
      _status = null;
      _error = null;
    });
    _toast('Keenable Key 已删除');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
          backgroundColor: canvas,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: const Text('Keenable 搜索',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(pageHorizontalPadding, 12,
                    pageHorizontalPadding, pageBottomPadding),
                children: [
                  const GradientHeader(
                    icon: CupertinoIcons.globe,
                    title: '联网搜索',
                    detail: '群聊/任务开启后，成员回复前先搜索，结果带来源链接进上下文。'
                        '免费额度每月 10 万次。',
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    GestureDetector(
                      onLongPress: () async {
                        await Clipboard.setData(ClipboardData(text: _error!));
                        _toast('错误已复制');
                      },
                      child: Surface(
                        child: Text('$_error\n（长按复制）',
                            style: const TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: Color(0xFFD9534F))),
                      ),
                    ),
                  ],
                  const SectionHeading('Key'),
                  Surface(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const FieldLabel('Keenable API Key'),
                          TextField(
                            controller: _keyController,
                            keyboardType: TextInputType.text,
                            decoration: appInputDecoration(
                                '粘贴在 keenable.ai 注册后生成的 Key'),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _status ??
                                'Key 只存本机安全存储；导出备份含 Key 明文，'
                                    '与 API Key 同等保管。',
                            style: TextStyle(
                                fontSize: 12, height: 1.55, color: muted),
                          ),
                          const SizedBox(height: 14),
                          Row(children: [
                            Expanded(
                              child: SizedBox(
                                height: buttonHeight,
                                child: FilledButton(
                                  onPressed: _busy ? null : _saveAndTest,
                                  style: FilledButton.styleFrom(
                                      backgroundColor: ink,
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              buttonRadius))),
                                  child: Text(_busy ? '测试中…' : '保存并测试连接'),
                                ),
                              ),
                            ),
                            if (_hasKey) ...[
                              const SizedBox(width: 10),
                              IconButton(
                                tooltip: '删除 Key',
                                onPressed: _busy ? null : _deleteKey,
                                icon: const Icon(CupertinoIcons.trash,
                                    color: Color(0xFFD9534F)),
                              ),
                            ],
                          ]),
                        ]),
                  ),
                  const SectionHeading('隐私提醒'),
                  Surface(
                    child: Text(
                      '搜索问题会被 Keenable 记录（查询、链接与结果）。'
                      '涉及账号、证件、财务、私人信息的私密问题不要开启联网搜索；'
                      '只搜公开资料。搜索失败会如实提示，成员不会编造来源。',
                      style: TextStyle(fontSize: 12, height: 1.6, color: muted),
                    ),
                  ),
                ],
              ),
      );
}
