# Task Engine v4 前台执行集成记录

日期：2026-12-27  
分支：`v2/ui-foundation`  
验证提交：`11335b6b5935abff6dfa4626d22d0dcf60e3f652`  
GitHub Actions：Run #103（`52042981638`）

## 本轮完成

本轮将任务创建与前台执行结果接入 v4 任务域持久化结构：

- 任务确认通过 `TaskRepository.confirmTask` 原子创建任务、参与者、角色快照、首轮运行记录及确认事件。
- 每个参与者开始运行时写入 run / participant 状态及 `participant.started` 事件。
- 成功结果写入 `member_outputs`，失败结果记录安全错误摘要、错误码及是否可重试。
- 任务结束时按必需参与者结果计算终态：全部成功为“已完成”、部分成功为“部分完成”、全部失败为“执行失败”。
- 保留旧 `task_results` 写入以兼容现有结果页面。
- 凭证仅写入引用标识，不把 API Key 明文写入任务域新表。

## 当前边界

这不是完整的后台任务引擎。当前模型请求仍由前台 `AppController` 通过并行 Future 执行，以下能力尚未完成：

- Prompt Composer 尚未接入模型请求；已保存的角色快照尚未真正注入请求提示词。
- Context Resolver 尚未实现；首期不应自动注入历史会话或文件内容。
- Worker / 后台调度、取消、重试、断点恢复尚未实现。
- 主持人独立汇总、依赖图执行、任务事件详情界面尚未实现。

因此，不应将本轮描述为“完整任务引擎已完成”。

## 自动化验证

Run #103 的以下步骤均成功：

- 应用任务 v4 patch
- `flutter analyze --no-fatal-infos`
- `flutter test`
- `Build APK using current CI signing`
- Source artifact 与 Android APK artifact 上传

本轮下载并检查了 source artifact 的嵌套源码包，确认其中包含：

- `lib/data/task_repository.dart`
- `lib/state/app_controller.dart`
- `lib/screens/tasks.dart`
- `test/task_repository_database_test.dart`

APK artifact 已下载，内部文件为 `app-release.apk`。CI 成功仅证明构建流程完成，不等于已完成真机安装、覆盖安装、签名持久性或完整业务验收。

## 下一阶段

1. 实现 Prompt Composer，从任务创建时冻结的角色快照读取完整角色定义。
2. 按系统规则、任务要求、授权上下文、角色快照、执行指令的层级构造模型请求。
3. 将 Composer 输出真正传入模型适配层，并补齐角色字段注入、特殊字符、禁止事项、输出格式及成员角色隔离测试。
4. 实现 Context Resolver，首期只允许任务目标自身作为上下文，并记录每次纳入或拒绝的上下文项。
5. 再推进 Worker、取消、重试和恢复机制。
