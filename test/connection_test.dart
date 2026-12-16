import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zorg_remote/connection.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the open workspaces are kept on the phone, in their order', () async {
    expect(await loadOpenWorkspaces(), isEmpty);

    await saveOpenWorkspaces(['blog', 'zorg']);

    expect(await loadOpenWorkspaces(), ['blog', 'zorg']);
  });

  test('the agent command is claude until another one is saved', () async {
    expect(await loadAgentCommand(), 'claude');

    await saveAgentCommand('perso');

    expect(await loadAgentCommand(), 'perso');
  });
}
