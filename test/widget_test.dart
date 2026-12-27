import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/cupertino.dart';
import 'package:model_office/main.dart';

void main() {
  testWidgets('V2 shell exposes exactly four primary destinations', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    expect(find.text('工作台'), findsWidgets);
    expect(find.text('会话'), findsOneWidget);
    expect(find.text('任务'), findsWidgets);
    expect(find.text('档案'), findsOneWidget);
    expect(find.text('成员管理'), findsNothing);
  });

  testWidgets('member management is inside settings', (tester) async {
    await tester.pumpWidget(const ModelOfficeApp());
    await tester.tap(find.byIcon(CupertinoIcons.gearshape));
    await tester.pumpAndSettle();
    expect(find.text('成员管理'), findsOneWidget);
  });
}
