import 'package:flutter_test/flutter_test.dart';
import 'package:zorg_remote/model.dart';
import 'package:zorg_remote/protocol.dart';

import 'fake_zorg.dart';

void main() {
  test('a QR code of Zorg gives the address and token of its pairing', () {
    final pairing = Pairing.fromQrCode(
      '{"host":"100.64.0.1","port":7676,"token":"abc"}',
    )!;

    expect(pairing.uri.toString(), 'ws://100.64.0.1:7676/');
    expect(pairing.token, 'abc');
    expect(Pairing.fromJson(pairing.toJson())!.host, '100.64.0.1');
  });

  test('a QR code that is not a pairing of Zorg gives nothing', () {
    expect(Pairing.fromQrCode('https://example.com'), isNull);
    expect(Pairing.fromQrCode('{"host":"100.64.0.1","port":"7676"}'), isNull);
  });

  test('the hello and commands follow version 1 of the protocol', () {
    expect(helloFrame('abc'), {'type': 'hello', 'token': 'abc', 'version': 1});
    expect(
      commandFrame(4, 'set_task_done', {
        'workspace': 'zorg',
        'list': 1,
        'task': 2,
        'done': true,
      }),
      {
        'type': 'command',
        'id': 4,
        'command': 'set_task_done',
        'workspace': 'zorg',
        'list': 1,
        'task': 2,
        'done': true,
      },
    );
  });

  test('a state frame becomes workspaces, agents and task lists', () {
    final state = ZorgState.fromFrame(DemoState().frame());

    final blog = state.workspaces.last;
    expect(blog.name, 'Blog');
    expect(blog.projects.first.branch, 'draft/zorg-remote');
    expect(blog.projects.last.branch, isNull);

    final tests = state.agents.first;
    expect(tests.state, AgentState.waitingForPermission);
    expect(state.agents[1].isFinishedUnread, isTrue);
    expect(state.agents[2].state, AgentState.working);

    final todo = state.taskLists.first;
    expect(todo.workspaceId, 'zorg');
    expect(todo.open.map((task) => task.id), [1, 2]);
    expect(todo.done.single.id, 3);
    expect(
      todo.tasks.first.reference,
      'crates/zorg_terminal_tab/src/tab.rs:878-886',
    );
  });
}
