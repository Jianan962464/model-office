import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:model_office/models/entities.dart';
import 'package:model_office/state/app_controller.dart';
import 'package:model_office/screens/shell.dart';

class TasksPage extends StatelessWidget{
 const TasksPage({super.key});
 @override Widget build(BuildContext context){
  final c=context.watch<AppController>();
  return Column(children:[pageTitle('任务',action:IconButton(onPressed:()=>_create(context),icon:const Icon(Icons.add))),
   Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(18,4,18,18),children:c.tasks.map((t)=>Card(margin:const EdgeInsets.only(bottom:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(17),side:const BorderSide(color:Color(0xFFE9EDF2))),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:4),
    leading:const Icon(Icons.assignment_outlined),title:Text(t.title),subtitle:Text('\${t.status} · \${t.prompt}',maxLines:1,overflow:TextOverflow.ellipsis),
    trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>TaskDetail(task:t)))))).toList()))
  ]);
 }
 Future<void> _create(BuildContext context)async{
  final c=context.read<AppController>();final title=TextEditingController(),prompt=TextEditingController();final selected=<String>{};
  await showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('创建任务'),
   content:SizedBox(width:360,child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:title,decoration:const InputDecoration(labelText:'任务名称')),
    TextField(controller:prompt,minLines:2,maxLines:5,decoration:const InputDecoration(labelText:'任务目标与要求')),
    const SizedBox(height:8),Flexible(child:ListView(shrinkWrap:true,children:c.members.map((m)=>CheckboxListTile(value:selected.contains(m.id),title:Text(m.name),onChanged:(v)=>set((){v==true?selected.add(m.id):selected.remove(m.id);}))).toList()))
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('取消')),FilledButton(onPressed:()async{
    if(title.text.trim().isEmpty||prompt.text.trim().isEmpty)return;
    if(selected.isEmpty){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('请至少选择一个任务成员')));
      return;
    }
    await c.createAndExecuteTask(
      title.text.trim(), prompt.text.trim(),
      c.members.where((m)=>selected.contains(m.id)).toList());
    if(ctx.mounted)Navigator.pop(ctx);
   },child:const Text('创建并执行'))])));
 }
}

class TaskDetail extends StatefulWidget{
 const TaskDetail({super.key,required this.task});final WorkTask task;
 @override State<TaskDetail> createState()=>_TaskDetailState();
}
class _TaskDetailState extends State<TaskDetail>{
 @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_)=>context.read<AppController>().loadTaskResults(widget.task.id));}
 @override Widget build(BuildContext context){
  final c=context.watch<AppController>();final rows=c.results[widget.task.id]??[];
  return Scaffold(appBar:AppBar(title:Text(widget.task.title)),body:ListView(padding:const EdgeInsets.all(16),children:[
   Text('状态：\${widget.task.status}',style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:12),
   const Text('任务目标',style:TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:6),Text(widget.task.prompt),
   const SizedBox(height:18),const Text('成员结果',style:TextStyle(fontWeight:FontWeight.bold)),
   ...rows.map((r)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('\${r.memberName} · \${r.status}',style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:6),Text(r.content)
   ]))))
  ]));
 }
}
