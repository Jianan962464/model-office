from pathlib import Path

p=Path("lib/screens/shell.dart")
s=p.read_text().replace("fontSize: 32, height: 1.12","fontSize: 28, height: 1.15")
s=s.replace("EdgeInsets.fromLTRB(22, 20, 16, 16)","EdgeInsets.fromLTRB(20, 18, 16, 14)")
p.write_text(s)

p=Path("lib/screens/home.dart")
s=p.read_text()
s=s.replace(
 "decoration:BoxDecoration(color:const Color(0xFF26364A),borderRadius:BorderRadius.circular(16))",
 "decoration:BoxDecoration(gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xFF1677F9),Color(0xFF3D9BFF)]),borderRadius:BorderRadius.circular(22),boxShadow:const [BoxShadow(color:Color(0x222D82E8),blurRadius:18,offset:Offset(0,8))])"
)
s=s.replace("padding:const EdgeInsets.all(16),children:[","padding:const EdgeInsets.fromLTRB(18,0,18,18),children:[")
s=s.replace("fontSize:20,fontWeight:FontWeight.bold","fontSize:21,fontWeight:FontWeight.w700")
p.write_text(s)

p=Path("lib/screens/chats.dart")
s=p.read_text()
s=s.replace("ListView(padding:const EdgeInsets.symmetric(horizontal:14),children:[","ListView(padding:const EdgeInsets.fromLTRB(18,4,18,18),children:[")
s=s.replace("Card(child:ListTile(leading:Icon(chat.kind=='group'?Icons.groups:Icons.smart_toy_outlined),",
 "Card(margin:const EdgeInsets.only(bottom:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(17),side:const BorderSide(color:Color(0xFFE9EDF2))),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:4),leading:CircleAvatar(backgroundColor:const Color(0xFFEAF2FF),child:Icon(chat.kind=='group'?Icons.groups:Icons.smart_toy_outlined,color:const Color(0xFF1677F9))),")
p.write_text(s)

p=Path("lib/screens/tasks.dart")
s=p.read_text()
s=s.replace("ListView(padding:const EdgeInsets.symmetric(horizontal:14),children:","ListView(padding:const EdgeInsets.fromLTRB(18,4,18,18),children:")
s=s.replace("Card(child:ListTile(","Card(margin:const EdgeInsets.only(bottom:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(17),side:const BorderSide(color:Color(0xFFE9EDF2))),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:4),")
p.write_text(s)

p=Path("lib/screens/archive.dart")
s=p.read_text()
s=s.replace("ListView(padding:const EdgeInsets.symmetric(horizontal:14),children:","ListView(padding:const EdgeInsets.fromLTRB(18,4,18,18),children:")
s=s.replace("Card(child:ListTile(","Card(margin:const EdgeInsets.only(bottom:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(17),side:const BorderSide(color:Color(0xFFE9EDF2))),child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:4),")
p.write_text(s)
print("Applied shared spacing, blue dashboard hero, and consistent card geometry.")
