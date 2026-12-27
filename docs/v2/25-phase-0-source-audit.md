# Model Office V2：Phase 0 现有工程源码审计报告

> 审计日期：2026-12-27  
> 审计对象：GitHub Actions 最近一次成功构建准备后的 Flutter 源码工件  
> 来源仓库：`Jianan962464/model-office`  
> 构建分支：`main`  
> 构建提交：`412626ced3e74006bc79c32cc8a95ffa06b4e4cf`  
> Workflow Run：`51920101623`，Run #84  
> Source Artifact：`model-office-source`，Artifact ID `17900564635`  
> 说明：该工件由 CI 从仓库 source ZIP 解包并应用全部构建补丁后，在 Flutter 依赖解析前打包；它是当前可取得的 CI 准备态源码，不等于 v2/ui-foundation 分支已包含这些 Flutter 文件。

## 1. 审计结论

Phase 0 已完成主要源码层面的初步审计，确认当前工程采用：
- Flutter / Dart，Android 优先；
- SQLite / sqflite，本地数据库文件名 `model_office_v1.db`；
- 当前数据库 schema version 3；
- `flutter_secure_storage ^9.2.2` 保存共享 API Key 与成员独立 API Key；
- `http ^1.2.2` 直接调用 OpenAI 兼容接口；
- `provider` 管理应用状态；
- 目前没有 WorkManager、前台服务或独立任务执行队列依赖。

当前源码不需要重新建立模型成员、API 配置、聊天和任务基础表。后续应在现有数据库上增量迁移，并保留原始聊天记录。

**任务引擎开发尚未开始。** 当前任务实现是简单的并行模型请求，不具备第 20–24 号文档要求的持久化调度、角色快照、重试审计、取消、进程恢复和部分成功状态。

## 2. 工程依赖核对

| 依赖 | 当前版本约束 | 实际用途 |
|---|---|---|
| Flutter | CI 使用 stable channel，未固定具体 SDK patch 版本 | UI 与 Android App |
| Dart | `>=3.3.0 <4.0.0` | 语言 |
| sqflite | `^2.3.3+1` | SQLite 数据库 |
| path | `^1.9.0` | 数据库路径 |
| flutter_secure_storage | `^9.2.2` | API 凭证安全存储抽象 |
| http | `^1.2.2` | 供应商 HTTP 请求 |
| provider | `^6.1.2` | 状态管理 |
| uuid | `^4.5.1` | 实体 ID |
| flutter_markdown | `^0.7.4` | Markdown 内容展示 |

未发现 Drift、SQLCipher、WorkManager、Riverpod、后台任务队列等依赖。当前 CI 使用 Flutter stable，Android 工程在缺失时由 `flutter create --platforms=android` 生成，因此 Android Gradle Plugin、compileSdk、targetSdk 和 minSdk 尚未由仓库源码固定。必须在实际 CI 构建日志/生成产物中补齐这些版本事实。

## 3. 数据库现状

### 3.1 文件与迁移

文件：`lib/data/app_database.dart`

- 数据库名：`model_office_v1.db`
- 当前 schema version：3
- v1→v2：为 members 增加 `use_own_credentials` 和 `base_url_override`。
- v2→v3：为 members 增加 `deleted_was_enabled`。
- 新建数据库在 onCreate 中直接创建当前表结构。

当前 AppDatabase 提供 all / put / update / remove / raw 等通用访问方法；`put` 使用 SQLite `ConflictAlgorithm.replace`。没有统一 Repository/DAO 分层，也没有显式事务用例封装。

### 3.2 现有表

| 表 | 当前用途 | V2 处理建议 |
|---|---|---|
| api_profiles | 供应商配置元数据 | 原表复用 |
| members | 模型成员与参数 | 原表复用，历史成员 ID 保持不变 |
| chats | 单聊/群聊会话 | 原表复用，不重建 |
| messages | 消息历史 | 原表复用，不迁移覆盖 |
| groups_data | 群聊元数据 | 原表复用 |
| group_members | 群聊成员关系 | 原表复用 |
| tasks | 任务基础记录 | 增量扩展或关联新任务域表 |
| task_results | 当前任务成员输出 | 保留历史；制定兼容读取/迁移映射 |
| reports | 报告 | 原表复用 |

当前表定义未声明外键约束。messages 有 `(session_id, created_at)` 索引；任务相关表未见相应索引、唯一尝试约束或事件序列约束。

## 4. 凭证存储现状

文件：`lib/services/model_api.dart`、`lib/main.dart`

- App 启动时创建 `const FlutterSecureStorage()` 并注入 ModelApi。
- 共享凭证 key 名：`api_key_<apiId>`。
- 成员独立凭证 key 名：`member_api_key_<memberId>`。
- ModelMember 只保存 `use_own_credentials` 和可选 `base_url_override`，未把 API Key 写入 SQLite。
- ModelApi 按成员是否启用独立凭证决定读取成员 Key 或共享 API Key。

审计边界：
- 代码证明使用 flutter_secure_storage API，但本次未对 Android Keystore 运行时行为、备份排除规则、设备迁移和密钥恢复做真机验证。
- 删除成员是软删除，不会清除其独立凭证；这有利于恢复，但需要在未来“永久删除”流程中明确清理策略。
- addApi/addMember 的数据库写入与安全存储写入不是同一事务；若安全存储写入失败，可能留下没有可用凭证的配置/成员记录。后续应加入失败补偿或先写凭证再提交元数据的可靠流程。

## 5. API 适配器现状

ModelApi 直接使用单个 `http.Client`：
- `/models` 用于模型目录；
- `/chat/completions` 用于模型实际调用；
- 支持共享 Key 与成员级 Key/Base URL 覆盖；
- 流式请求按 SSE 的 `data:` 行解析；
- 模型实际调用测试与 API 连接测试已有独立方法。

已发现的可靠性缺口：
1. `complete()` 的 90 秒 timeout 作用于 send 请求等待响应头，响应流本身没有独立 idle timeout。
2. 没有显式取消令牌/请求中断接口。
3. 任务失败直接把 `e.toString()` 存入 task_results.content，没有统一错误分类和脱敏策略。
4. 任务运行没有 provider request ID、提示词哈希、输入快照、token usage 或供应商幂等能力记录。
5. 旧的 `fetchModels(ApiProfile)` 与新 `fetchModelsWithCredentials` 并存，目录请求行为不完全统一，后续应收敛到同一适配器路径。
6. `_uri` 默认补 `/v1`，尚未形成逐供应商 Base URL 规范化与兼容性测试矩阵。

## 6. 当前任务执行实现审计

文件：`lib/state/app_controller.dart`、`lib/screens/tasks.dart`、`lib/models/entities.dart`

现状：
- tasks 表字段：id、title、prompt、status、created_at、source_session_id。
- task_results 表字段：id、task_id、member_id、member_name、status、content。
- `executeTask` 将任务状态更新为“正在执行”，用 `Future.wait` 并行调用所有选中成员，调用结束后写入结果。
- 成员失败和成功分别写入 task_results。
- 最终状态通过成功结果数量决定：0 成功为失败，至少 1 成功即标记“已完成”。

问题：
- 部分成员成功、部分失败时错误地显示整体“已完成”，没有 partial_success。
- 没有 ParticipantRun / attempt_no，重试会缺少独立运行历史。
- 没有任务确认幂等记录；重复触发可能重复调用。
- 没有取消任务、超时状态、未知结果状态。
- 进程终止后没有恢复扫描；“正在执行”可能永久残留。
- 任务输出只在调用完全结束后写入；没有可恢复的流式片段记录。
- 没有角色库、RoleSnapshot 或任务提示词组合器接入。
- 任务没有上下文授权记录。
- 没有主持人独立汇总、交付物实体或事件时间线。
- task_results 没有任务级运行顺序、唯一性或 created_at。
- 当前任务页创建后立即执行，没有独立预览与确认快照流程。

因此现有任务模块只能视为基础并发调用演示/初级功能，不能称为持久化任务执行引擎。

## 7. UI 与产品约束差异

当前 CI 准备态源码 `lib/screens/shell.dart` 仍定义五项底部导航：工作台、聊天、成员、任务、档案；与 V2 已确认的四项导航（工作台、会话、任务、档案）和“设置→成员管理”归属不一致。

当前键盘静态扫描：
- 未发现 `TextInputType.visiblePassword`。
- 未发现 `TextInputType.url`。
- Base URL 使用 `TextInputType.text`。
- API Key 输入使用 `obscureText: false`，未使用安全键盘类型。
- 当前静态检查不能替代不同 Android 输入法的真机复制粘贴/键盘遮挡验收。

当前工程仍为原始五导航实现，不是 V2 UI 原型的 Flutter 实现。不能把原型页面视为已合并到 App。

## 8. 对第 23 号数据模型的必要修订

第 23 号文档作为目标模型可以保留，但实施映射必须调整：
- 不新建第二套 model_members 或 api_configs；关联现有 members / api_profiles。
- 不重建 chats / messages / groups_data / group_members。
- 新任务域优先新增 task_participants、role_snapshots、participant_runs、member_outputs、task_events、run_context_items、task_artifacts、task_summaries 等表。
- 现有 tasks 与 task_results 不应直接删除。采用增量字段或迁移映射，为旧任务标记 legacy schema/version；旧 task_results 作为历史结果保留。
- 任务详情 Repository 应同时兼容旧任务与新任务，避免升级后历史任务消失。
- 所有新表和索引通过 schema version 4+ 的显式 onUpgrade 迁移创建。
- 新任务确认时使用 sqflite transaction；不需要仅为“架构整洁”立即引入 Drift。

## 9. 实施决策建议

1. 首期保留 sqflite，围绕现有 AppDatabase 增加事务能力和 Repository 层；待复杂查询/代码生成确有收益时再评估 Drift。
2. 保留 flutter_secure_storage，增加凭证引用抽象与删除补偿；不把 Key 复制到任务表。
3. 保留 ModelApi 作为供应商适配器的起点，逐步抽出 ProviderAdapter 接口，不一次性重写聊天调用。
4. 先实现任务域 schema v4 迁移、旧任务兼容和 ParticipantRun 持久化，再接角色快照与任务执行。
5. 后台执行不是首个 MVP 的阻塞项；先保证前台任务的可靠持久化、部分成功和进程恢复状态识别。
6. 在确认生成 Android 工程的 targetSdk / minSdk 后，再决定 WorkManager / 前台服务方案。
7. V2 UI 按已冻结的四导航架构单独实现；不继续沿用当前五导航页面结构。

## 10. CI 验证证据与限制

最近一次审计所对应的 Actions Run #84：
- Prepare Flutter project：成功；
- 全部补丁步骤：成功；
- `flutter pub get`：成功；
- `flutter analyze --no-fatal-infos`：成功；
- `flutter test`：成功；
- `flutter build apk --release`：成功；
- APK Artifact 上传：成功。

这是该 main 分支构建提交的 CI 证据，不代表 v2/ui-foundation 分支当前文档提交已经触发构建，也不代表真机 API 调用、后台恢复、Keystore 或新任务引擎验收完成。

本次本地审计环境没有安装 Flutter / Dart SDK，因此未在本地重复运行 flutter analyze 或 flutter test。

## 11. Phase 0 结论

**源码审计初步完成（仍有未决平台验证项）**

现有工程的技术栈足够承接 V2 任务引擎，无须另起一套 Flutter 工程或数据库。下一步进入 Phase 1 时，应以 schema version 4+ 增量迁移为起点，先建立任务域 Repository、事务和运行记录，再逐步接入角色快照与执行协调器。

尚未完成的审计项：生成 Android 工程的精确 SDK/Gradle 版本、Keystore 真机验证、设备备份行为、旧任务数据样本迁移测试、供应商网络错误与流式中断测试。
