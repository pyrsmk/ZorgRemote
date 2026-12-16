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

  test('the hello and commands follow version 2 of the protocol', () {
    expect(helloFrame('abc', ['zorg']), {
      'type': 'hello',
      'token': 'abc',
      'version': 2,
      'open': ['zorg'],
    });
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

  test(
    'a state frame becomes the catalog, workspaces, agents and task lists',
    () {
      final state = ZorgState.fromFrame(DemoState().frame());

      expect(state.catalog.map((entry) => entry.name), [
        'Zorg',
        'Zorg Remote',
        'Blog',
        'Notes',
        'Website',
      ]);
      expect(state.catalog.last.folders, ['~/Dev/site']);
      expect(state.workspaces.map((workspace) => workspace.id), [
        'zorg',
        'remote',
        'blog',
        'notes',
      ]);

      final blog = state.workspaces[2];
      expect(blog.name, 'Blog');
      expect(blog.running, isTrue);
      expect(blog.projects.first.branch, 'draft/zorg-remote');
      expect(blog.projects.last.branch, isNull);
      expect(state.workspaces.last.running, isFalse);

      final tests = state.agents.first;
      expect(tests.workspaceId, 'zorg');
      expect(tests.state, AgentState.waitingForPermission);
      expect(state.agents[1].isFinishedUnread, isTrue);
      expect(state.agents[2].state, AgentState.working);
      expect(state.agents.last.state, AgentState.asleep);
      expect(state.agents.last.workspaceId, 'notes');

      final todo = state.taskLists.first;
      expect(todo.workspaceId, 'zorg');
      expect(todo.open.map((task) => task.id), [1, 2]);
      expect(todo.done.single.id, 3);
      expect(
        todo.tasks.first.reference,
        'crates/zorg_terminal_tab/src/tab.rs:878-886',
      );
    },
  );
}
