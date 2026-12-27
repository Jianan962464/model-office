# Model Office V2：任务执行应用接口契约

> 版本：0.1  
> 状态：技术无关的应用层契约草案；不绑定 REST、GraphQL、RPC 或具体后端框架  
> 依赖：第 09 号任务中心 UI 规格、第 19 号任务角色规格、第 20 号任务执行引擎架构

## 1. 契约原则

- 以下是逻辑命令/查询，不代表接口已经实现。
- 客户端只提交用户意图，不直接创建 worker、拼接真实授权上下文或调用供应商。
- 所有写命令需要用户身份、工作空间权限、幂等键和请求追踪 ID。
- 服务端返回持久化后的状态；客户端不得自行推断任务成功。
- 所有 ID 均为不透明标识符，客户端不解析其内部结构。
- API Key、访问令牌和供应商鉴权头绝不进入客户端请求/响应的任务对象。

## 2. 命令与查询目录

### 2.1 任务草稿

**CreateTaskDraft**
- 输入：title、goal、background、deliverable_spec、constraints、execution_mode、participants[]、context_grants[]。
- 输出：task_id、status=draft、draft_version、validation_warnings[]。
- 规则：不触发模型调用；成员、角色与资料只做初步校验。

**UpdateTaskDraft**
- 输入：task_id、expected_draft_version、待更新字段。
- 输出：最新 draft_version、validation_warnings[]。
- 规则：乐观并发控制；确认后不可再以草稿接口修改快照。

**PreviewTaskExecution**
- 输入：task_id、draft_version。
- 输出：成员清单、模型标识、角色定义摘要、执行顺序/依赖、上下文来源清单、调用步骤数量、能力限制、风险提示。
- 规则：不发起模型调用；不返回密钥；不得将估算费用/时间伪装成确定值。

### 2.2 确认、取消和重试

**ConfirmTask**
- 输入：task_id、draft_version、idempotency_key、用户确认的预览摘要哈希。
- 输出：task_id、status、confirmed_at、参与成员运行摘要。
- 规则：在服务端校验草稿版本与预览哈希一致后冻结快照并排队。相同幂等键重复提交返回同一任务结果，不创建重复任务。

**RequestTaskCancellation**
- 输入：task_id、reason（可选）。
- 输出：task_id、status=cancelling 或 cancelled、cancel_requested_at。
- 规则：阻止未开始步骤；对运行中调用尽力取消；不能承诺供应商立即中断。

**RetryParticipantRun**
- 输入：task_id、participant_id、failed_run_id、retry_mode、idempotency_key。
- retry_mode：same_snapshot（默认）或 approved_revision。
- 输出：new_run_id、attempt_no、status。
- 规则：只能重试符合策略的失败运行；默认沿用任务和角色快照。approved_revision 必须附显式新版本并保留原运行。

### 2.3 查询

**GetTask**
- 输出：任务主信息、任务快照版本、状态、成员状态汇总、时间戳和可用操作。
- 不返回敏感凭证或未授权内容。

**ListTasks**
- 输入：分页游标、搜索词、状态筛选、排序。
- 输出：任务摘要列表和 next_cursor。
- 规则：默认最近活动倒序；筛选和搜索不改变服务端真实状态。

**GetParticipantRuns**
- 输入：task_id、participant_id（可选）、分页游标。
- 输出：运行尝试历史、状态、开始/结束时间、错误安全说明、用量（若供应商真实提供）。

**GetParticipantOutput**
- 输入：run_id。
- 输出：原始成员输出、结构化内容、附件引用、来源元数据。
- 规则：必须通过任务和工作空间对象级权限检查。

**GetTaskEvents**
- 输入：task_id、after_sequence（可选）。
- 输出：有序事件和 next_sequence。
- 规则：事件只追加；断线后可按 sequence 补拉，不能依赖客户端本地事件完整性。

**GetTaskArtifacts**
- 输入：task_id、分页游标。
- 输出：交付物元数据、下载/打开的短时授权引用、来源 run_id。
- 规则：不暴露对象存储永久凭证或内部存储路径。

## 3. 任务草稿与确认请求示意

以下为逻辑 JSON 示例，字段可根据最终协议映射，不代表现有 API：

```json
{
  "title": "比较三种方案",
  "goal": "基于提供资料比较方案并列出风险",
  "background": "项目背景与当前约束",
  "deliverable_spec": {
    "format": "markdown",
    "sections": ["执行摘要", "比较表", "风险", "未决问题"]
  },
  "constraints": {
    "language": "zh-CN",
    "must_separate_fact_and_inference": true
  },
  "execution_mode": "parallel",
  "participants": [
    {
      "member_id": "member_opaque_id_1",
      "role_id": "role_review",
      "depends_on": []
    },
    {
      "member_id": "member_opaque_id_2",
      "role_id": "role_research",
      "depends_on": []
    }
  ],
  "context_grants": [
    {
      "source_type": "user_file",
      "source_id": "file_opaque_id_1",
      "purpose": "本任务分析输入"
    }
  ]
}
```

角色定义必须由服务端根据 role_id 读取并在确认事务中复制为 RoleSnapshot。客户端传来的 role_id 不是权限证明；自定义角色需先校验属于当前用户/工作空间。

## 4. 标准响应与错误

统一响应元数据建议包含：
- request_id；
- server_time；
- schema_version；
- data；
- warnings[]。

错误分类：
- `VALIDATION_ERROR`：字段、角色定义或依赖关系不合法；
- `MEMBER_UNAVAILABLE`：成员停用、未配置或最近验证失败；
- `CONTEXT_ACCESS_DENIED`：请求资料无权访问；
- `DRAFT_VERSION_CONFLICT`：草稿已被其他请求更新；
- `PREVIEW_STALE`：预览后草稿变化，需重新预览；
- `IDEMPOTENCY_CONFLICT`：同幂等键用于不同请求；
- `RATE_LIMITED`：应用层或供应商限流；
- `PROVIDER_AUTH_FAILED`：供应商鉴权失败；
- `PROVIDER_MODEL_UNAVAILABLE`：模型不可用或不存在；
- `PROVIDER_TIMEOUT`：供应商调用超时；
- `RUN_NOT_RETRYABLE`：运行不满足重试条件；
- `TASK_ALREADY_TERMINAL`：任务已进入不可执行终态；
- `INTERNAL_ERROR`：通用内部错误，客户端仅显示安全说明。

错误响应不得包含 API Key、Authorization Header、原始堆栈、供应商返回的敏感头部或未授权上下文内容。

## 5. 事件契约

事件统一字段：
- event_id；
- task_id；
- sequence；
- event_type；
- occurred_at；
- actor_type / actor_id；
- schema_version；
- payload（只包含必要安全元数据）。

示例事件类型：
- task.draft_created
- task.previewed
- task.confirmed
- task.status_changed
- participant.queued
- participant.preparing
- participant.started
- participant.output_chunk（若采用流式；需定义分块序号）
- participant.succeeded
- participant.failed
- participant.retry_scheduled
- participant.cancel_requested
- participant.cancelled
- context.grant_resolved
- context.grant_denied
- prompt.composed
- artifact.created
- summary.started
- summary.succeeded
- summary.failed
- task.completed
- task.partially_completed
- task.failed
- task.cancelled

事件 payload 只存 prompt_hash、template_version、source_id 列表、状态与错误代码等安全元数据；不默认存放完整 prompt、密钥或完整文件正文。

## 6. 幂等、并发和一致性

- CreateTaskDraft 可由客户端请求 ID 防止重复草稿，但不要求同一用户永远只能有一个草稿。
- ConfirmTask 必须幂等；幂等键至少覆盖用户、工作空间、task_id 和确认请求摘要。
- RetryParticipantRun 必须幂等，避免双击产生重复供应商请求。
- UpdateTaskDraft 使用 expected_draft_version，防止多个设备静默覆盖。
- 任务快照、参与者快照、角色快照和“待调度”事件必须原子提交；若采用事件外发，应使用事务 outbox 或等价可靠机制。
- 外部模型调用无法与数据库事务形成真正原子操作；必须记录 run 状态并处理未知结果，不得宣称 exactly-once 调用。
- 任务事件 sequence 在同一 task_id 内单调递增。

## 7. 客户端行为约定

- 创建任务：草稿可保存；预览状态与草稿版本绑定；草稿变化后必须重新预览。
- 确认执行：按钮进入提交中状态，成功前不显示“已创建”；网络超时后使用同一幂等键查询/重试。
- 运行中：按服务端事件刷新，不用本地动画伪造进度。
- 取消：显示“正在请求取消”，服务端确认后再显示“已取消”。
- 重试：明确显示重试成员、失败原因和是否沿用原角色快照。
- 查看输出：成员原始输出与主持人汇总分区展示。
- 事件断线：按最后 sequence 补拉，不能把断线当作任务停止。
- 输入行为：所有文本输入继续使用正常系统键盘，支持系统输入法、复制粘贴与编辑；禁止安全键盘。

## 8. 契约验收清单

- [ ] 预览接口只读，不触发模型调用。
- [ ] 确认请求校验草稿版本与预览摘要。
- [ ] 重复确认不会创建重复任务。
- [ ] 任务快照、角色快照和待调度事件一致提交。
- [ ] 任务与运行查询均执行对象级权限检查。
- [ ] 成员原始输出只能按 run_id 追加，不可被汇总覆盖。
- [ ] 重试产生新 run_id，历史尝试保留。
- [ ] 取消状态表达与供应商实际能力一致。
- [ ] 事件断线后可按 sequence 补齐。
- [ ] 错误响应不泄露密钥、堆栈或未授权资料。
- [ ] 任何接口均不向客户端返回 API Key。
- [ ] 预览、确认和执行使用一致的快照版本。

## 9. 尚待 ADR 决策

本契约不决定接口传输协议、鉴权方案、流式协议、数据库、事件总线或文件存储。应在后端部署形态和安全模型明确后分别形成 ADR。


## 10. 本地优先实现映射

根据第 22 号 ADR，本契约描述的是应用层命令/查询，不要求所有操作都通过 HTTP 远程 API 实现。V2 MVP 可由 Flutter 本地 Application Service + Repository 实现：
- CreateTaskDraft / UpdateTaskDraft：本地草稿用例与数据库事务。
- PreviewTaskExecution：本地只读预览，不触发网络模型调用。
- ConfirmTask：本地事务冻结快照并写入持久化调度记录。
- RetryParticipantRun / RequestTaskCancellation：本地应用服务发出命令，由调度器处理。
- GetTask / GetParticipantRuns / GetParticipantOutput / GetTaskEvents / GetTaskArtifacts：本地 Repository 查询。

供应商 API 只由 Provider Adapter 调用，不把供应商调用接口暴露给 UI。未来若增加同步服务，可复用领域契约并增加远程同步接口，但不能让远程服务器成为本地任务创建与历史读取的强制依赖。

接口中的 idempotency_key 在本地通过唯一约束/命令记录实现；任务事件 sequence 由同一数据库事务内的任务级序列分配。多设备冲突处理仅在引入 Sync Layer 后另行定义。
