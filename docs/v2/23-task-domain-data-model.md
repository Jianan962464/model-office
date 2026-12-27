# Model Office V2：任务域数据模型与本地持久化设计

> 版本：0.1  
> 状态：逻辑数据模型草案，待与现有数据库源码核对  
> 依赖：第 19 号角色体系、第 20 号执行引擎架构、第 21 号应用接口契约、第 22 号本地优先 ADR

## 1. 设计原则

1. 任务、角色、成员、运行、消息输出和档案是不同实体，不得把全部内容塞入单个 JSON 字段。
2. 任务确认后保存不可变执行快照；角色库和成员配置后续变化不反向修改历史任务。
3. 每一次真实模型调用都是独立 ParticipantRun，重试新增记录，不覆盖旧记录。
4. 成员原始输出、主持人汇总和最终交付物分别存储。
5. API Key 不进入本数据模型，只保存凭证引用。
6. UI 通过 Repository / DAO 访问数据；状态变更由领域服务与执行协调器完成。
7. 时间统一存储 UTC 时间戳；展示时转换设备本地时区。
8. 删除采用软删除或受控级联策略；历史引用必须可追溯。

## 2. 实体关系概览

```mermaid
erDiagram
  TASK ||--o{ TASK_PARTICIPANT : has
  TASK ||--o{ TASK_EVENT : records
  TASK ||--o{ TASK_ARTIFACT : produces
  TASK ||--o{ TASK_SUMMARY : may_have
  TASK_PARTICIPANT ||--o{ PARTICIPANT_RUN : executes
  TASK_PARTICIPANT ||--|| ROLE_SNAPSHOT : uses
  PARTICIPANT_RUN ||--o| MEMBER_OUTPUT : returns
  PARTICIPANT_RUN ||--o{ RUN_CONTEXT_ITEM : consumes
  PARTICIPANT_RUN ||--o{ RUN_USAGE : reports
  TASK_ARTIFACT }o--|| PARTICIPANT_RUN : derived_from
  TASK_SUMMARY }o--o{ PARTICIPANT_RUN : summarizes
  TASK_PARTICIPANT }o--|| MODEL_MEMBER : references
```

## 3. 表结构草案

字段类型使用逻辑类型，最终映射 SQLite 类型。

### 3.1 tasks

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK，UUID/ULID |
| title | TEXT | 非空 |
| goal | TEXT | 非空 |
| background | TEXT | 可空 |
| deliverable_spec_json | TEXT | JSON，交付物定义 |
| constraints_json | TEXT | JSON，用户约束 |
| execution_mode | TEXT | parallel / sequential / dependency_graph |
| status | TEXT | 任务状态机 |
| task_snapshot_version | INTEGER | 确认时递增并冻结 |
| prompt_template_version | TEXT | 使用的提示词模板版本 |
| required_completion_json | TEXT | 必需成员/步骤与完成条件 |
| created_at | INTEGER | UTC epoch ms |
| confirmed_at | INTEGER | 可空 |
| started_at | INTEGER | 可空 |
| finished_at | INTEGER | 可空 |
| cancel_requested_at | INTEGER | 可空 |
| deleted_at | INTEGER | 软删除时间，可空 |

索引：status + created_at；created_at；deleted_at。

### 3.2 task_participants

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| task_id | TEXT | FK tasks.id |
| member_id | TEXT | FK 现有模型成员实体 |
| member_display_snapshot | TEXT | 确认时成员显示名称 |
| provider_type_snapshot | TEXT | 供应商适配器标识 |
| model_id_snapshot | TEXT | 模型 ID |
| member_config_version | TEXT | 配置版本标识 |
| credential_ref | TEXT | 安全存储引用，不是密钥 |
| model_parameters_json | TEXT | 本次执行参数快照 |
| role_snapshot_id | TEXT | FK role_snapshots.id |
| execution_order | INTEGER | 顺序执行位置 |
| dependency_ids_json | TEXT | 依赖 participant/step ID |
| is_required | INTEGER | 是否为任务完成必需项 |
| is_summarizer | INTEGER | 是否承担主持人汇总 |
| status | TEXT | 成员级汇总状态 |
| created_at | INTEGER | UTC epoch ms |

约束：同一 task_id 内 participant ID 唯一；member_id 可重复与否由产品策略控制，默认同一成员在同一任务只出现一次，避免重复派发歧义。角色与成员分离，同一成员在不同任务可拥有不同 role_snapshot。

### 3.3 role_snapshots

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| task_id | TEXT | FK tasks.id |
| participant_id | TEXT | FK task_participants.id |
| source_role_id | TEXT | 角色库来源 ID，可空 |
| source_role_version | INTEGER | 来源版本 |
| name | TEXT | 角色名称快照 |
| duty | TEXT | 职责 |
| context_scope | TEXT | 上下文范围声明 |
| output_format | TEXT | 产出格式 |
| forbidden | TEXT | 禁止事项 |
| collaboration_rules | TEXT | 协作规则 |
| snapshot_hash | TEXT | 内容摘要哈希 |
| created_at | INTEGER | UTC epoch ms |

快照在任务确认事务中写入，创建后不可更新。修订必须新建快照并关联新的执行修订记录。

### 3.4 participant_runs

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| task_id | TEXT | FK tasks.id |
| participant_id | TEXT | FK task_participants.id |
| attempt_no | INTEGER | 从 1 开始 |
| status | TEXT | queued / preparing / running / succeeded / failed / cancelled / timed_out / outcome_unknown / skipped |
| prompt_template_version | TEXT | 实际模板版本 |
| prompt_hash | TEXT | 最终提示词摘要 |
| input_snapshot_ref | TEXT | 受控输入快照引用 |
| provider_request_id | TEXT | 可空 |
| started_at | INTEGER | 可空 |
| finished_at | INTEGER | 可空 |
| duration_ms | INTEGER | 可空 |
| error_code | TEXT | 可空 |
| error_message_safe | TEXT | 脱敏用户可见说明 |
| retryable | INTEGER | 是否可重试 |
| created_at | INTEGER | UTC epoch ms |

唯一约束：participant_id + attempt_no。重试新增 attempt_no，不更新旧运行的输入或输出。网络请求已发出但结果无法确认时标记 outcome_unknown。

### 3.5 member_outputs

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| run_id | TEXT | UNIQUE FK participant_runs.id |
| content_text | TEXT | 原始文本输出 |
| structured_json | TEXT | 可选结构化输出 |
| output_status | TEXT | partial / final |
| content_hash | TEXT | 内容摘要 |
| created_at | INTEGER | UTC epoch ms |

流式输出可另建 run_output_chunks 表，以 run_id + sequence 唯一约束追加；完成后可合并生成 final output，但不能丢失必要的流式审计记录。

### 3.6 run_context_items

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| run_id | TEXT | FK participant_runs.id |
| source_type | TEXT | user_text / file / archive / participant_output / system_reference |
| source_id | TEXT | 原始来源 ID |
| grant_reason | TEXT | 本次任务授权目的 |
| content_hash | TEXT | 注入内容摘要 |
| included | INTEGER | 是否实际注入 |
| denied_reason | TEXT | 未授权原因，可空 |
| created_at | INTEGER | UTC epoch ms |

此表记录来源与授权判定，不默认复制完整敏感正文。真实上下文由 Context Resolver 按当前权限解析；未授权内容不进入 prompt。

### 3.7 task_events

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| task_id | TEXT | FK tasks.id |
| sequence | INTEGER | 同任务内单调递增 |
| event_type | TEXT | 事件类型 |
| actor_type | TEXT | user / system / participant |
| actor_id | TEXT | 可空 |
| payload_safe_json | TEXT | 仅安全元数据 |
| occurred_at | INTEGER | UTC epoch ms |
| schema_version | INTEGER | 事件 schema 版本 |

唯一约束：task_id + sequence。事件追加写入，不能原位修改；纠错通过追加补偿事件表达。

### 3.8 task_artifacts

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| task_id | TEXT | FK tasks.id |
| source_run_id | TEXT | FK participant_runs.id，可空 |
| name | TEXT | 展示名称 |
| mime_type | TEXT | MIME |
| local_uri | TEXT | 应用私有目录中的受控引用 |
| size_bytes | INTEGER | 可空 |
| content_hash | TEXT | 完整性校验 |
| created_at | INTEGER | UTC epoch ms |
| archived_at | INTEGER | 可空 |

附件文件正文不直接塞入 SQLite；数据库保存元数据和应用私有目录引用。删除和导出必须同时处理文件与元数据。

### 3.9 task_summaries

| 字段 | 类型 | 约束/说明 |
|---|---|---|
| id | TEXT | PK |
| task_id | TEXT | FK tasks.id |
| summary_run_id | TEXT | FK participant_runs.id |
| input_run_ids_json | TEXT | 实际纳入汇总的运行 ID |
| summary_text | TEXT | 汇总输出 |
| status | TEXT | queued / running / succeeded / failed |
| created_at | INTEGER | UTC epoch ms |

主持人汇总独立存储，不能替代 member_outputs。

## 4. 与现有实体的关系

现有项目可能已经存在 model_members、api_configs、conversations、messages、archives 等表。上述模型中的 member_id 必须引用现有模型成员主键，不应再创建第二套模型成员表。

任务参与者只保存执行时必要的非秘密配置快照。API Key 不复制进 task_participants。credential_ref 指向平台安全存储中的凭证项；若凭证被用户删除或失效，历史任务仍可读，但不能保证重新调用成功。

本数据模型不重建单聊/群聊消息系统，也不改变成员单聊唯一且持续累积的产品规则。

## 5. 事务边界

### 确认任务事务

同一个 SQLite 事务内：
1. 校验草稿版本和成员引用。
2. 插入 tasks 的确认快照。
3. 插入 task_participants。
4. 插入 role_snapshots。
5. 插入 queued participant_runs 或调度记录。
6. 插入 task.confirmed 与 participant.queued 事件。
7. 提交事务。

任何一步失败则整体回滚，不能留下只有任务主记录却没有角色快照的半成品。

### 成员运行完成事务

同一事务内保存：
- ParticipantRun 最终状态；
- MemberOutput；
- 用量元数据（仅供应商真实返回时）；
- 对应事件；
- 后续可调度步骤记录（若策略要求）。

不得先向 UI 显示成功，再异步尝试保存输出。

## 6. 删除、保留和导出

- 删除角色库模板不删除 role_snapshots。
- 删除模型成员采用软删除；历史 task_participants 保留 member_id 与 member_display_snapshot。
- 删除 API 配置前检查成员引用；历史任务仍保留供应商和模型标识快照，但不保留密钥。
- 删除任务时按用户明确操作和保留策略处理附件、输出、事件和派生汇总；不能只删除 tasks 主表导致孤儿记录。
- 导出任务时包含任务定义、角色快照、成员运行、原始输出、汇总和附件；默认排除 API Key、凭证引用内部值和安全日志。

## 7. 索引与性能

首期至少建立：
- task_participants(task_id, created_at)
- participant_runs(task_id, participant_id, attempt_no)
- task_events(task_id, sequence)
- task_artifacts(task_id, created_at)
- run_context_items(run_id, included)
- tasks(status, created_at)

长文本输出和附件避免在任务列表查询中一次性加载；列表仅查摘要与状态，进入详情后按需读取。

## 8. 数据完整性与测试

- [ ] 任务确认事务原子性测试。
- [ ] 角色库修改/删除后历史快照不变测试。
- [ ] 成员软删除后历史任务可读测试。
- [ ] 同一参与者 attempt_no 唯一约束测试。
- [ ] 事件 sequence 并发递增测试。
- [ ] 任务取消与迟到响应的事件顺序测试。
- [ ] outcome_unknown 不被自动重试测试。
- [ ] 输出落库失败时不得向 UI 报成功。
- [ ] 附件删除与数据库元数据一致性测试。
- [ ] 数据库迁移和旧版本升级回滚/恢复测试。
- [ ] 凭证内容不会进入数据库、导出、事件或日志的扫描测试。

## 9. 待源码审计确认

此模型是目标数据模型，不代表仓库现有数据库结构。进入实现前必须读取当前源码 ZIP、定位真实数据库层和成员/API 配置表，逐项形成迁移映射；禁止直接按本稿新建重复实体或破坏现有聊天历史。
