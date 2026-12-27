# Model Office V2：任务域 Schema v4 首期实现说明

> 日期：2026-12-27  
> 分支：`v2/ui-foundation`  
> 状态：代码已提交，等待本分支 CI 构建与测试  
> 依据：第 23、24、25 号文档

## 1. 本次实现范围

本次只落地 Phase 1 的基础数据层，不接入现有任务 UI，不替换当前任务执行流程，不宣称已完成真实任务引擎。

实现内容：
- SQLite schema 从 v3 升级到 v4；
- 保留现有 api_profiles、members、chats、messages、groups_data、group_members、tasks、task_results、reports；
- 为 tasks 增加 schema_version、execution_mode、updated_at、confirmed_at、finished_at；
- 新增 8 张任务域表；
- 增加 AppDatabase.transaction；
- 新增 TaskRepository.confirmTask，在一个数据库事务中创建任务、成员快照、角色快照、首轮 queued run 和事件；
- 新增角色定义完整性与 credential_ref 输入校验测试。

## 2. 新增表

| 表 | 作用 | 关键约束 |
|---|---|---|
| task_participants | 本任务参与者与成员配置快照 | task/member 外键；同任务同成员唯一 |
| role_snapshots | 本任务角色定义不可变快照 | 关联 task 和 participant |
| participant_runs | 每个成员每次运行尝试 | participant_id + attempt_no 唯一 |
| member_outputs | 成员原始输出 | run_id 唯一 |
| run_context_items | 上下文来源与授权判定记录 | 关联 run |
| task_events | 任务追加式事件 | task_id + sequence 唯一 |
| task_artifacts | 任务交付物元数据 | 关联 task，可关联 run |
| task_summaries | 主持人独立汇总 | 关联 task，可关联 summary run |

## 3. 旧数据兼容

- schema v3 升级到 v4 时，旧 tasks 行的 schema_version 默认设为 1，明确标识旧结构任务。
- 新 Repository 创建的任务 schema_version=2。
- 不删除、不覆盖 task_results。
- 不迁移或重写聊天、成员和 API 配置数据。
- 新增表使用 IF NOT EXISTS，迁移路径仅在 oldVersion < 4 执行。
- 新数据库 onCreate 直接创建 v4 表结构。

## 4. 事务行为

TaskRepository.confirmTask：
1. 校验任务基础字段、执行模式、参与者数量和成员唯一性。
2. 校验每个任务角色必须包含职责、上下文范围、产出格式、禁止事项、协作规则。
3. 开启 SQLite 事务。
4. 创建任务主记录。
5. 追加 task.confirmed 事件。
6. 逐个写入 task_participants、role_snapshots、participant_runs。
7. 逐个追加 participant.queued 事件。
8. 任一写入失败时由 SQLite 回滚整个事务。

credential_ref 只允许传入非空引用标识；本接口没有 API Key 字段，不能将密钥正文写入任务表。

## 5. 本次未实现

- 任务 UI 尚未改为调用 TaskRepository。
- 尚未接入角色库的真实选择与快照构建。
- 尚未实现 Prompt Composer、Context Resolver 和 Provider Adapter 新接口。
- 尚未实现 Worker、并行调度、重试、取消、进程恢复。
- 尚未实现真实输出写入 member_outputs。
- 尚未实现数据库自动化迁移测试和 Android 真机验证。
- 尚未确认 Android targetSdk/minSdk/Gradle 精确版本。

## 6. 验证

本地静态 SQLite 验证覆盖：
- v3 旧任务升级后保留且 schema_version=1；
- 新任务可写入参与者、角色快照、运行和事件；
- 重复 participant attempt_no 被唯一约束拒绝；
- 重复 task event sequence 被唯一约束拒绝；
- 违反成员外键时，事务回滚不留下半任务。

Dart / Flutter 的编译、静态分析与测试以本分支 GitHub Actions Run 为准。CI 尚未结束前不宣称 Flutter 构建通过。

## 7. 后续

CI 通过后，Phase 1 下一步补充真实 sqflite 数据库迁移测试，验证从 v1、v2、v3 数据库升级到 v4 的完整路径；之后才把任务确认入口切换到 TaskRepository。任何旧任务读取兼容问题都必须先解决。
