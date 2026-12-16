import 'package:flutter_test/flutter_test.dart';
import 'package:zorg_remote/model.dart';
import 'package:zorg_remote/protocol.dart';

import 'fake_zorg.dart';

void main() {
  test('the last line of an agent is shown without its Markdown', () {
    expect(
      plainText('## Here it is: **the picker** works in `my_file.dart`'),
      'Here it is: the picker works in my_file.dart',
    );
    expect(
      plainText('- see [the docs](https://x.y) and *this*'),
      'see the docs and this',
    );
  });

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

  test('the hello and commands follow version 4 of the protocol', () {
    expect(helloFrame('abc', ['zorg']), {
      'type': 'hello',
      'token': 'abc',
      'version': 4,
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

  test('an agent waiting for a question is told apart from a permission', () {
    final demo = DemoState();
    demo.agent('zorg-tests')['request'] = {
      'kind': 'permission',
      'tool': 'Bash',
      'summary': 'cargo test',
      'options': ['Yes', 'No'],
    };
    demo.agent('remote-ui')['request'] = {
      'kind': 'question',
      'id': 'toolu_1',
      'questions': [
        {
          'question': 'Which theme?',
          'header': 'Theme',
          'multi': true,
          'options': [
            {'label': 'Latte', 'description': 'Light'},
            {'label': 'Mocha'},
          ],
        },
      ],
    };
    demo.agent('zorg-review')['last'] = 'All good.';
    final state = ZorgState.fromFrame(demo.frame());
    Agent agent(String id) => state.agents.firstWhere((a) => a.id == id);

    final permission = agent('zorg-tests');
    expect(permission.state, AgentState.waitingForPermission);
    expect(permission.summary, 'Bash: cargo test');
    expect((permission.request! as PermissionRequest).options, ['Yes', 'No']);

    final question = agent('remote-ui');
    expect(question.state, AgentState.waitingForAnswer);
    final asked = (question.request! as QuestionRequest).questions.single;
    expect(asked.multi, isTrue);
    expect(asked.header, 'Theme');
    expect(question.request!.id, 'toolu_1');
    expect(permission.request!.id, isNull);
    expect(asked.options.first.description, 'Light');
    expect(asked.options.last.description, isNull);

    expect(agent('zorg-review').summary, 'All good.');
    expect(agent('zorg-docs').request, isNull);
  });

  test('a thread entry keeps its role, tool and files', () {
    final tool = threadEntry(
      toolEntry('t1', 'Edit', 'lib/a.dart', error: true),
    );
    expect(tool.role, EntryRole.tool);
    expect(tool.tool, 'Edit');
    expect(tool.summary, 'lib/a.dart');
    expect(tool.error, isTrue);

    final answer = threadEntry(
      assistantEntry(
        'a1',
        'See the APK.',
        files: [
          fileFrame(
            '/build/ZorgRemote-0.3.0.apk',
            42,
            'application/vnd.android.package-archive',
          ),
          fileFrame('/tmp/shot.png', 7, 'image/png'),
        ],
      ),
    );
    expect(answer.role, EntryRole.assistant);
    expect(answer.time, DateTime.utc(2026, 12, 16, 10, 0, 1));
    expect(answer.files.first.isApk, isTrue);
    expect(answer.files.first.name, 'ZorgRemote-0.3.0.apk');
    expect(answer.files.last.isImage, isTrue);
  });
}
