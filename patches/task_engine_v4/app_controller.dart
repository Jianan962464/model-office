import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:model_office/data/app_database.dart';
import 'package:model_office/data/task_repository.dart';
import 'package:model_office/models/entities.dart';
import 'package:model_office/services/model_api.dart';
import 'package:model_office/services/task_prompt_composer.dart';

class AppController extends ChangeNotifier {
  AppController(this.db,this.api);
  final AppDatabase db;
  final ModelApi api;
  final _uuid=const Uuid();
  bool loading=true;
  String? error;
  List<ApiProfile> apis=[];
  List<ModelMember> members=[];
  List<ModelMember> deletedMembers=[];
  List<ChatSession> chats=[];
  List<WorkTask> tasks=[];
  final Map<String,List<ChatMessage>> messages={};
  final Map<String,List<TaskResult>> results={};

  Future<void> initialize() async {
    try {
      apis=(await db.all('api_profiles',order:'created_at DESC')).map(ApiProfile.fromMap).toList();
      members=(await db.all('members',where:'deleted=0',order:'created_at DESC')).map(ModelMember.fromMap).toList();
      deletedMembers=(await db.all('members',where:'deleted=1',order:'created_at DESC')).map(ModelMember.fromMap).toList();
      chats=(await db.all('chats',where:'archived=0',order:'updated_at DESC')).map(ChatSession.fromMap).toList();
      tasks=(await db.all('tasks',order:'created_at DESC')).map(WorkTask.fromMap).toList();
    } catch(e) { error=e.toString(); }
    loading=false; notifyListeners();
  }

  Future<void> refresh() async {
    apis=(await db.all('api_profiles',order:'created_at DESC')).map(ApiProfile.fromMap).toList();
    members=(await db.all('members',where:'deleted=0',order:'created_at DESC')).map(ModelMember.fromMap).toList();
    deletedMembers=(await db.all('members',where:'deleted=1',order:'created_at DESC')).map(ModelMember.fromMap).toList();
    chats=(await db.all('chats',where:'archived=0',order:'updated_at DESC')).map(ChatSession.fromMap).toList();
    tasks=(await db.all('tasks',order:'created_at DESC')).map(WorkTask.fromMap).toList();
    notifyListeners();
  }
  String id()=>_uuid.v4();
  Future<ApiProfile> addApi({required String name,required String baseUrl,required String provider,required String key}) async {
    final a=ApiProfile(id:id(),name:name,baseUrl:baseUrl,provider:provider,createdAt:DateTime.now().millisecondsSinceEpoch);
    await db.put('api_profiles',a.toMap()); await api.saveKey(a.id,key); await refresh(); return a;
  }
  Future<void> updateApiKey(String apiId,String key)=>api.saveKey(apiId,key);
  Future<void> updateApiProfile(ApiProfile a,{required String name,required String baseUrl}) async {
    await db.put('api_profiles',ApiProfile(id:a.id,name:name.trim(),baseUrl:baseUrl.trim(),provider:a.provider,createdAt:a.createdAt).toMap()); await refresh();
  }
  Future<void> deleteApiProfile(ApiProfile a) async {
    final linked=await db.all('members',where:'api_id=?',args:[a.id]);
    if(linked.isNotEmpty) throw Exception('该配置仍有关联模型成员，请先迁移或删除成员');
    await db.remove('api_profiles','id=?',[a.id]); await api.deleteKey(a.id); await refresh();
  }
  Future<void> replaceApiKey(String apiId,String key) async {
    if(key.trim().isEmpty) throw Exception('API Key 不能为空');
    await api.saveKey(apiId,key.trim());
  }

  Future<List<String>> modelsFor(ApiProfile a)=>api.fetchModels(a);
  Future<List<String>> modelsForCredentials(String url,String key)=>api.fetchModelsWithCredentials(baseUrl:url,key:key);
  Future<List<String>> modelsForMember(ModelMember m) async { final a=apis.firstWhere((x)=>x.id==m.apiId); return api.fetchModelsForMember(a,m); }

  Future<String> testModel(ApiProfile a,String model)=>api.testConnection(a,model);
  Future<ModelMember> addMember({required String apiId,required String name,required String modelId,
    bool useOwnCredentials=false,String? memberApiKey,String? baseUrlOverride}) async {
    final m=ModelMember(id:id(),apiId:apiId,name:name,modelId:modelId,
      useOwnCredentials:useOwnCredentials,baseUrlOverride:baseUrlOverride,
      createdAt:DateTime.now().millisecondsSinceEpoch);
    await db.put('members',m.toMap());
    if(useOwnCredentials && (memberApiKey??'').trim().isNotEmpty) {
      await api.saveMemberKey(m.id,memberApiKey!.trim());
    }
    await _ensureDirectChat(m); await refresh(); return m;
  }

  Future<String> testMemberCredentials(ApiProfile profile,String name,String modelId,
      {required bool useOwnCredentials,String? memberApiKey,String? baseUrlOverride}) async {
    final pending=ModelMember(id:'pending-test',apiId:profile.id,name:name,modelId:modelId,
      useOwnCredentials:useOwnCredentials,baseUrlOverride:baseUrlOverride);
    return api.testMemberConnection(profile,pending,keyOverride:memberApiKey);
  }
  Future<void> updateMember(ModelMember current,{required String name,required String modelId,required double temperature,required int maxTokens,required bool useOwnCredentials,String? memberApiKey,String? baseUrlOverride}) async {
    final supplied=memberApiKey?.trim()??'';
    if(useOwnCredentials&&!current.useOwnCredentials&&supplied.isEmpty) throw Exception('切换为独立凭证时必须填写 API Key');
    final profile=apis.firstWhere((a)=>a.id==current.apiId);
    final next=ModelMember(id:current.id,apiId:current.apiId,name:name.trim(),modelId:modelId.trim(),temperature:temperature,maxTokens:maxTokens,enabled:current.enabled,deleted:current.deleted,createdAt:current.createdAt,useOwnCredentials:useOwnCredentials,baseUrlOverride:(baseUrlOverride??'').trim().isEmpty?null:baseUrlOverride!.trim());
    await api.testMemberConnection(profile,next,keyOverride:supplied.isEmpty?null:supplied);
    if(useOwnCredentials&&supplied.isNotEmpty) await api.saveMemberKey(current.id,supplied);
    if(!useOwnCredentials) await api.deleteMemberKey(current.id);
    await db.put('members',next.toMap());
    await db.update('chats',{'title':next.name},'kind=? AND member_id=?',['direct',next.id]); await refresh();
  }
  Future<void> renameMember(ModelMember m,String name) async {
    final next=ModelMember(id:m.id,apiId:m.apiId,name:name,modelId:m.modelId,temperature:m.temperature,maxTokens:m.maxTokens,enabled:m.enabled,deleted:m.deleted,createdAt:m.createdAt,useOwnCredentials:m.useOwnCredentials,baseUrlOverride:m.baseUrlOverride);
    await db.put('members',next.toMap()); await refresh();
  }
  Future<void> softDeleteMember(ModelMember m) async {
    await db.update('members',{'deleted':1,'deleted_was_enabled':m.enabled?1:0,'enabled':0},'id=?',[m.id]); await refresh();
  }
  Future<void> restoreMember(ModelMember m) async {
    final rows=await db.all('members',where:'id=?',args:[m.id]);
    if(rows.isEmpty) throw Exception('成员记录不存在');
    final enabled=(rows.first['deleted_was_enabled'] as int? ?? 1)==1;
    await db.update('members',{'deleted':0,'enabled':enabled?1:0},'id=?',[m.id]);
    await _ensureDirectChat(ModelMember(id:m.id,apiId:m.apiId,name:m.name,modelId:m.modelId,temperature:m.temperature,maxTokens:m.maxTokens,enabled:enabled,deleted:false,createdAt:m.createdAt,useOwnCredentials:m.useOwnCredentials,baseUrlOverride:m.baseUrlOverride)); await refresh();
  }
  Future<void> setMemberEnabled(ModelMember m,bool enabled) async {
    await db.update('members',{'enabled':enabled?1:0},'id=?',[m.id]);
    await refresh();
  }
  Future<void> _ensureDirectChat(ModelMember m) async {
    final existing=await db.all('chats',where:'kind=? AND member_id=?',args:['direct',m.id]);
    if(existing.isEmpty) {
      final c=ChatSession(id:id(),title:m.name,kind:'direct',memberId:m.id,updatedAt:DateTime.now().millisecondsSinceEpoch);
      await db.put('chats',c.toMap());
    }
  }
  Future<ChatSession> directChat(ModelMember m) async {
    await _ensureDirectChat(m);
    final rows=await db.all('chats',where:'kind=? AND member_id=?',args:['direct',m.id]);
    final c=ChatSession.fromMap(rows.first); if(c.title!=m.name) await db.update('chats',{'title':m.name},'id=?',[c.id]);
    await refresh(); return c;
  }
  Future<ChatSession> createGroup(String title,List<ModelMember> selected,{String rules='',String? hostId}) async {
    final gid=id();
    await (await db.db).insert('groups_data',{'id':gid,'title':title,'host_member_id':hostId,'work_rules':rules,'created_at':DateTime.now().millisecondsSinceEpoch});
    for(final m in selected) {
      await (await db.db).insert('group_members',{'group_id':gid,'member_id':m.id,'role':'成员'});
    }
    final c=ChatSession(id:id(),title:title,kind:'group',groupId:gid,updatedAt:DateTime.now().millisecondsSinceEpoch);
    await db.put('chats',c.toMap()); await refresh(); return c;
  }
  Future<List<ChatMessage>> loadMessages(String sessionId) async {
    final rows=await db.all('messages',where:'session_id=?',args:[sessionId],order:'created_at ASC');
    final list=rows.map(ChatMessage.fromMap).toList(); messages[sessionId]=list; notifyListeners(); return list;
  }
  Future<void> sendUserMessage(ChatSession chat,String content,{String? replyToId}) async {
    final msg=ChatMessage(id:id(),sessionId:chat.id,role:'user',content:content,createdAt:DateTime.now().millisecondsSinceEpoch,replyToId:replyToId);
    await db.put('messages',msg.toMap()); await loadMessages(chat.id);
    await db.update('chats',{'updated_at':DateTime.now().millisecondsSinceEpoch},'id=?',[chat.id]);
  }
  Future<String> callMember(ChatSession chat,ModelMember member,{required void Function(String) onChunk}) async {
    final apiProfile=apis.firstWhere((a)=>a.id==member.apiId);
    final history=messages[chat.id]??await loadMessages(chat.id);
    final payload=history.map((m)=>{'role':m.role=='assistant'?'assistant':'user','content':m.content}).toList();
    final answer=await api.complete(api:apiProfile,member:member,messages:payload,onChunk:onChunk);
    final msg=ChatMessage(id:id(),sessionId:chat.id,role:'assistant',content:answer,createdAt:DateTime.now().millisecondsSinceEpoch,memberId:member.id,memberName:member.name);
    await db.put('messages',msg.toMap()); await loadMessages(chat.id);
    await db.update('chats',{'updated_at':DateTime.now().millisecondsSinceEpoch},'id=?',[chat.id]);
    return answer;
  }

  Future<WorkTask> createAndExecuteTask(
      String title, String prompt, List<ModelMember> selected,
      {String? sourceSessionId}) async {
    if (selected.isEmpty) throw Exception('至少选择一个任务成员');
    final now = DateTime.now().millisecondsSinceEpoch;
    final task = WorkTask(
      id: id(), title: title, prompt: prompt, status: '等待中',
      createdAt: now, sourceSessionId: sourceSessionId);
    final repository = TaskRepository(db);
    final drafts = selected.map((member) {
      final profile = apis.firstWhere((item) => item.id == member.apiId);
      return TaskParticipantDraft(
        memberId: member.id, memberDisplayName: member.name,
        providerType: profile.provider, modelId: member.modelId,
        modelParameters: <String, Object?>{
          'temperature': member.temperature, 'max_tokens': member.maxTokens,
        },
        credentialRef: member.useOwnCredentials
            ? 'member:${member.id}' : 'api:${member.apiId}',
        roleName: '执行成员',
        roleDuty: '围绕任务目标独立完成分配工作，并提供可核验的结果。',
        contextScope: '仅使用本任务目标及明确提供的上下文，不得假定可访问其他会话。',
        outputFormat: '结论、关键依据、限制与未知项。',
        forbidden: '不得编造事实、数据、来源或未执行的操作。',
        collaborationRules: '保持独立判断；发现信息不足或与其他结果冲突时明确说明。',
      );
    }).toList();

    await repository.confirmTask(
      taskId: task.id, title: title, prompt: prompt, createdAt: now,
      sourceSessionId: sourceSessionId, participants: drafts);
    await refresh();

    final participantRows = await repository.participants(task.id);
    final runRows = await repository.runs(task.id);
    final participantByMember = {
      for (final row in participantRows) row['member_id'] as String: row,
    };
    final runByParticipant = {
      for (final row in runRows) row['participant_id'] as String: row,
    };

    await Future.wait(selected.map((member) async {
      final participant = participantByMember[member.id]!;
      final participantId = participant['id'] as String;
      final run = runByParticipant[participantId]!;
      final runId = run['id'] as String;
      final startedAt = DateTime.now().millisecondsSinceEpoch;
      await repository.markRunStarted(
        taskId: task.id, participantId: participantId,
        runId: runId, startedAt: startedAt);
      try {
        final profile = apis.firstWhere((item) => item.id == member.apiId);
        // Always compose from the immutable role snapshot created with this task.
        final roleSnapshot = await repository.roleSnapshot(participantId);
        final messages = TaskPromptComposer.compose(
          taskPrompt: task.prompt,
          roleSnapshot: roleSnapshot,
        );
        final answer = await api.complete(
          api: profile, member: member,
          messages: messages,
          onChunk: (_) {});
        final finishedAt = DateTime.now().millisecondsSinceEpoch;
        await repository.recordRunSuccess(
          taskId: task.id, participantId: participantId, runId: runId,
          content: answer, finishedAt: finishedAt,
          durationMs: finishedAt - startedAt);
        await db.put('task_results', TaskResult(
          id: id(), taskId: task.id, memberId: member.id,
          memberName: member.name, status: '已完成', content: answer).toMap());
      } catch (_) {
        final finishedAt = DateTime.now().millisecondsSinceEpoch;
        await repository.recordRunFailure(
          taskId: task.id, participantId: participantId, runId: runId,
          finishedAt: finishedAt, durationMs: finishedAt - startedAt,
          errorCode: 'provider_error',
          safeMessage: '模型调用失败，请检查 API 配置或稍后重试。',
          retryable: true);
        await db.put('task_results', TaskResult(
          id: id(), taskId: task.id, memberId: member.id,
          memberName: member.name, status: '执行失败',
          content: '模型调用失败，请检查 API 配置或稍后重试。').toMap());
      }
    }));

    await repository.finishTask(task.id, DateTime.now().millisecondsSinceEpoch);
    await refresh();
    await loadTaskResults(task.id);
    return task;
  }

  Future<List<TaskResult>> loadTaskResults(String taskId) async {
    final rows=await db.all('task_results',where:'task_id=?',args:[taskId]);
    final list=rows.map(TaskResult.fromMap).toList(); results[taskId]=list; notifyListeners(); return list;
  }
  Future<List<Map<String,Object?>>> searchArchive(String q) async {
    final like='%$q%';
    return db.raw('''SELECT id,title,'chat' AS type,updated_at AS stamp FROM chats WHERE title LIKE ?
      UNION ALL SELECT id,title,'task' AS type,created_at AS stamp FROM tasks WHERE title LIKE ?
      UNION ALL SELECT id,title,'report' AS type,created_at AS stamp FROM reports WHERE title LIKE ?
      ORDER BY stamp DESC''',[like,like,like]);
  }
  Future<void> archiveChat(ChatSession c) async {
    await db.update('chats',{'archived':1},'id=?',[c.id]); await refresh();
  }
}
