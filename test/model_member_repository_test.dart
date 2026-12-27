import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:model_office/data/model_member_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('model members persist across repository instances', () async {
    final first = ModelMemberRepository();
    const member = ModelMemberConfig(
      id: 'member-1',
      name: '研究员',
      modelId: 'provider-model',
      apiProfileId: 'api-1',
      apiProfileName: '主 API',
    );
    await first.saveMember(member);

    final reloaded = await ModelMemberRepository().loadMembers();
    expect(reloaded, hasLength(1));
    expect(reloaded.single.name, '研究员');
    expect(reloaded.single.modelId, 'provider-model');
    expect(reloaded.single.apiProfileId, 'api-1');
  });

  test('deleting a member removes only that member', () async {
    final repository = ModelMemberRepository();
    const first = ModelMemberConfig(
        id: 'one',
        name: 'A',
        modelId: 'a',
        apiProfileId: 'api',
        apiProfileName: 'API');
    const second = ModelMemberConfig(
        id: 'two',
        name: 'B',
        modelId: 'b',
        apiProfileId: 'api',
        apiProfileName: 'API');
    await repository.saveMember(first);
    await repository.saveMember(second);
    await repository.deleteMember('one');

    final remaining = await repository.loadMembers();
    expect(remaining.map((member) => member.id).toList(), ['two']);
  });
}
