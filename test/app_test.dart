import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zorg_remote/main.dart';
import 'package:zorg_remote/notifications.dart';
import 'package:zorg_remote/protocol.dart';
import 'package:zorg_remote/session.dart';

import 'fake_zorg.dart';

class FakeNotifier implements Notifier {
  final shown = <int, ({String title, String body, String agentId})>{};
  late ValueChanged<String> open;
  bool permissionRequested = false;

  @override
  Future<void> start(ValueChanged<String> onOpen) async => open = onOpen;

  @override
  Future<void> requestPermission() async => permissionRequested = true;

  @override
  Future<void> show(
    int id, {
    required String title,
    required String body,
    required String agentId,
  }) async => shown[id] = (title: title, body: body, agentId: agentId);

  @override
  Future<void> cancel(int id) async => shown.remove(id);
}

class Remote {
  Remote(this.demo, this.zorg, this.notifier);

  late final ZorgSession session;
  final DemoState demo;
  final FakeZorg zorg;
  final FakeNotifier notifier;
  Pairing? stored = testPairing;
  List<String>? storedOpen;
  String? storedCommand;

  FakeConnection get zorgSide => zorg.last;

  Future<void> sendState(WidgetTester tester) async {
    zorgSide.receive(demo.frame());
    await tester.pump();
  }
}

Future<Remote> launch(
  WidgetTester tester, {
  bool syncing = true,
  Pairing? pairing = testPairing,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final demo = DemoState();
  final remote = Remote(demo, FakeZorg(), FakeNotifier());
  final notifier = remote.notifier;
  final session = remote.session = ZorgSession(
    connect: remote.zorg.connect,
    pairing: pairing,
    openWorkspaces: demo.open,
    storePairing: (pairing) async => remote.stored = pairing,
    storeOpenWorkspaces: (ids) async => remote.storedOpen = ids,
    storeAgentCommand: (command) async => remote.storedCommand = command,
  );
  addTearDown(session.dispose);
  await tester.pumpWidget(ZorgRemoteApp(session: session, notifier: notifier));
  if (syncing) {
    session.startSync();
    await tester.pump();
    await remote.sendState(tester);
  }
  return remote;
}

Finder tileOf(String name) => find.ancestor(
  of: find.textContaining(name, findRichText: true),
  matching: find.byType(ListTile),
);

void goToBackground(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void goToForeground(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
}

Future<void> openWorkspace(WidgetTester tester, String name) async {
  await tester.tap(find.text('Workspaces'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a phone without pairing offers to scan the QR code of Zorg', (
    tester,
  ) async {
    await launch(tester, syncing: false, pairing: null);

    expect(find.text('Scan the QR code'), findsOneWidget);
    expect(find.text('Start syncing'), findsNothing);
  });

  testWidgets(
    'syncing says hello with the token of the pairing, stopping closes the connection',
    (tester) async {
      final remote = await launch(tester, syncing: false);
      expect(find.text('Pair again'), findsOneWidget);

      await tester.tap(find.text('Start syncing'));
      await tester.pump();
      expect(
        remote.zorgSide.sent.first,
        helloFrame('secret', ['zorg', 'remote', 'blog', 'notes']),
      );
      expect(remote.zorgSide.sent.first['version'], 2);
      expect(find.text('Connecting to Zorg…'), findsWidgets);

      await remote.sendState(tester);
      expect(find.text('Connecting to Zorg…'), findsNothing);
      expect(find.text('Activity'), findsWidgets);

      await openSettings(tester);
      await tester.tap(find.text('Stop syncing'));
      await tester.pumpAndSettle();
      expect(remote.zorgSide.closed, isTrue);
      expect(find.text('Start syncing'), findsOneWidget);
    },
  );

  testWidgets('a pairing Zorg refuses is forgotten, with the reason', (
    tester,
  ) async {
    final remote = await launch(tester, syncing: false);
    await tester.tap(find.text('Start syncing'));
    await tester.pump();

    remote.zorgSide.receive({
      'type': 'refused',
      'reason': 'This phone is no longer paired.',
    });
    await tester.pumpAndSettle();

    expect(find.text('This phone is no longer paired.'), findsOneWidget);
    expect(find.text('Scan the QR code'), findsOneWidget);
    expect(remote.session.pairing, isNull);
    expect(remote.stored, isNull);
  });

  testWidgets('the activity lists every agent, the ones waiting first', (
    tester,
  ) async {
    await launch(tester);
    final names = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).textSpan!.toPlainText())
        .toList();

    expect(names, [
      'Zorg · Claude 2',
      'Zorg Remote · UI',
      'Zorg · Docs',
      'Zorg · Claude 1',
      'Blog · Draft',
      'Zorg · Review',
      'Zorg Remote · Theme',
      'Notes · Sorter',
    ]);
  });

  testWidgets('opening a finished agent marks it read once', (tester) async {
    final remote = await launch(tester);
    await tester.tap(tileOf('Docs'));
    await tester.pumpAndSettle();

    expect(remote.zorgSide.commands, [
      commandFrame(0, 'mark_read', {'agent': 'zorg-docs'}),
    ]);

    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    remote.demo.agent('zorg-docs')['unread'] = false;
    await remote.sendState(tester);
    expect(remote.session.agent('zorg-docs')!.unread, isFalse);
    expect(remote.zorgSide.commands, hasLength(1));
  });

  testWidgets('a message goes to the agent and stays in its thread', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(tileOf('Review'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Check the docs too');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();

    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'send',
      'agent': 'zorg-review',
      'text': 'Check the docs too',
    });
    remote.demo.agent('zorg-review')['state'] = 'working';
    await remote.sendState(tester);
    expect(find.text('Check the docs too'), findsOneWidget);

    await tester.tap(find.byTooltip('Stop'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand['command'], 'stop');
    expect(find.text('Interrupted'), findsOneWidget);
  });

  testWidgets('closing a busy agent asks first, an idle one closes at once', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(
      find.descendant(of: tileOf('Claude 1'), matching: find.byTooltip('More')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.text('Close “Claude 1”?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.commands, isEmpty);

    await tester.tap(
      find.descendant(of: tileOf('Review'), matching: find.byTooltip('More')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(remote.zorgSide.lastCommand['command'], 'close_agent');
    expect(remote.zorgSide.lastCommand['agent'], 'zorg-review');
  });

  testWidgets('a new agent opens once Zorg has started it', (tester) async {
    final remote = await launch(tester);
    await openWorkspace(tester, 'Blog');

    await tester.tap(find.byTooltip('New agent'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand['command'], 'start_agent');
    expect(remote.zorgSide.lastCommand['workspace'], 'blog');

    remote.zorgSide.answer(
      remote.zorgSide.lastCommand,
      extra: {'agent': 'blog-new'},
    );
    await tester.pump();
    remote.demo.agents.add(agentFrame('blog-new', 'blog', 'Claude 3'));
    await remote.sendState(tester);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Claude 3'), findsOneWidget);
  });

  testWidgets('closing a workspace only removes it from the phone, at once', (
    tester,
  ) async {
    final remote = await launch(tester);
    await openWorkspace(tester, 'Blog');

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(AppBar, 'Blog'),
        matching: find.byTooltip('More'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'set_open',
      'workspaces': ['zorg', 'remote', 'notes'],
    });
    expect(remote.storedOpen, ['zorg', 'remote', 'notes']);
    expect(remote.session.openWorkspaces, ['zorg', 'remote', 'notes']);
  });

  testWidgets('a workspace of Zorg is opened on the phone from its catalog', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(find.text('Workspaces'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open workspace'));
    await tester.pumpAndSettle();
    expect(find.text('~/Dev/site'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Blog'),
      ),
      findsNothing,
    );

    await tester.tap(find.text('Website'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'set_open',
      'workspaces': ['zorg', 'remote', 'blog', 'notes', 'site'],
    });
    expect(remote.storedOpen, ['zorg', 'remote', 'blog', 'notes', 'site']);

    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    remote.demo.open.add('site');
    await remote.sendState(tester);
    await tester.pumpAndSettle();
    expect(find.text('Website'), findsOneWidget);
    expect(find.byTooltip('Asleep'), findsNWidgets(2));
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a workspace deleted in Zorg leaves the phone', (tester) async {
    final remote = await launch(tester);
    remote.demo.workspaces.removeWhere(
      (workspace) => workspace['id'] == 'blog',
    );
    remote.demo.open.remove('blog');
    await remote.sendState(tester);

    expect(remote.session.openWorkspaces, ['zorg', 'remote', 'notes']);
    expect(remote.storedOpen, ['zorg', 'remote', 'notes']);
    expect(remote.zorgSide.commands, isEmpty);
  });

  testWidgets('an asleep agent shows asleep and can still be written to', (
    tester,
  ) async {
    final remote = await launch(tester);
    expect(
      find.descendant(of: tileOf('Sorter'), matching: find.text('Asleep')),
      findsOneWidget,
    );

    await tester.tap(tileOf('Sorter'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Sort the notes');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();

    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'send',
      'agent': 'notes-sort',
      'text': 'Sort the notes',
    });
  });

  testWidgets('a new agent starts with the command set in the settings', (
    tester,
  ) async {
    final remote = await launch(tester);
    await openSettings(tester);
    expect(find.text('claude'), findsOneWidget);

    await tester.tap(find.text('Agent command'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'perso');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('perso'), findsOneWidget);
    expect(remote.storedCommand, 'perso');

    await openWorkspace(tester, 'Blog');
    await tester.tap(find.byTooltip('New agent'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'start_agent',
      'workspace': 'blog',
      'agent_command': 'perso',
    });
  });

  testWidgets('an agent can be renamed from its screen', (tester) async {
    final remote = await launch(tester);
    await tester.tap(tileOf('Review'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Reviewer');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(remote.zorgSide.lastCommand['command'], 'rename_agent');
    expect(remote.zorgSide.lastCommand['name'], 'Reviewer');
  });

  testWidgets('an error of Zorg shows to the user', (tester) async {
    final remote = await launch(tester);
    await tester.tap(tileOf('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Reviewer');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    remote.zorgSide.answer(
      remote.zorgSide.lastCommand,
      error: 'This terminal is closed.',
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('This terminal is closed.'), findsOneWidget);
  });

  testWidgets(
    'a lost connection keeps the last state, disables actions and reconnects',
    (tester) async {
      final remote = await launch(tester);
      remote.zorg.reachable = false;
      remote.zorgSide.drop();
      await tester.pump();
      expect(find.textContaining('Zorg unreachable since'), findsOneWidget);
      expect(find.textContaining('Claude 2'), findsOneWidget);

      await tester.tap(tileOf('Claude 2'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(remote.zorg.connections, hasLength(1));

      remote.zorg.reachable = true;
      await tester.pump(const Duration(seconds: 2));
      expect(remote.zorg.connections, hasLength(2));
      expect(remote.zorgSide.sent.first['type'], 'hello');
      await remote.sendState(tester);
      expect(find.textContaining('unreachable'), findsNothing);
    },
  );

  testWidgets('Zorg is pinged, and a silent Zorg counts as lost', (
    tester,
  ) async {
    final remote = await launch(tester);
    remote.zorgSide.receive({'type': 'ping'});
    await tester.pump();
    expect(remote.zorgSide.sent.last, pongFrame);

    await tester.pump(const Duration(seconds: 15));
    expect(remote.zorgSide.sent.last, pingFrame);

    await tester.pump(const Duration(seconds: 15));
    expect(remote.zorgSide.closed, isTrue);
    expect(find.textContaining('Zorg unreachable since'), findsOneWidget);
  });

  testWidgets('a workspace shows its projects with their branch', (
    tester,
  ) async {
    await launch(tester);
    await openWorkspace(tester, 'Blog');
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();

    expect(find.text('~/Dev/blog'), findsOneWidget);
    expect(find.text('draft/zorg-remote'), findsOneWidget);
    expect(find.text('~/Documents/notes'), findsOneWidget);
    expect(find.byTooltip('New agent'), findsNothing);
  });

  testWidgets('tasks are added, checked, edited and deleted through Zorg', (
    tester,
  ) async {
    final remote = await launch(tester);
    await openWorkspace(tester, 'Zorg Remote');
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    expect(find.text('1 open · 1 done'), findsOneWidget);
    await tester.tap(find.text('Launch'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Notify the agents');
    await tester.pump();
    await tester.tap(find.byTooltip('Add'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'add_task',
      'workspace': 'remote',
      'list': 1,
      'text': 'Notify the agents',
    });

    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'set_task_done',
      'task': 1,
      'done': true,
    });

    await tester.tap(find.text('Pair with Zorg by a QR code.'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Pair by a QR code');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'edit_task',
      'task': 1,
      'text': 'Pair by a QR code',
    });

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Adapt the Catppuccin themes.'),
        matching: find.byTooltip('More'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'delete_task',
      'task': 2,
    });
  });

  testWidgets(
    'a new task list opens once Zorg has created it, and deleting one asks first',
    (tester) async {
      final remote = await launch(tester);
      await openWorkspace(tester, 'Blog');
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.text('No task list'), findsOneWidget);

      await tester.tap(find.byTooltip('New task list'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Posts');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(remote.zorgSide.lastCommand['command'], 'create_task_list');

      remote.zorgSide.answer(remote.zorgSide.lastCommand, extra: {'list': 7});
      await tester.pump();
      remote.demo.taskLists.add({
        'id': 7,
        'workspace': 'blog',
        'name': 'Posts',
        'tasks': <Frame>[],
      });
      await remote.sendState(tester);
      await tester.pumpAndSettle();
      expect(find.text('No task'), findsOneWidget);

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete “Posts”?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(remote.zorgSide.lastCommand, {
        ...remote.zorgSide.lastCommand,
        'command': 'delete_task_list',
        'workspace': 'blog',
        'list': 7,
      });
    },
  );

  testWidgets(
    'in the background, an agent waiting for a permission notifies until it works again',
    (tester) async {
      final remote = await launch(tester);
      expect(remote.notifier.permissionRequested, isTrue);
      goToBackground(tester);

      remote.demo.agent('zorg-review')['state'] = 'waiting_for_permission';
      await remote.sendState(tester);
      expect(
        remote.notifier.shown.values.single.title,
        'Zorg · Review asks for a permission',
      );

      remote.demo.agent('zorg-review')['state'] = 'working';
      await remote.sendState(tester);
      expect(remote.notifier.shown, isEmpty);
    },
  );

  testWidgets(
    'an agent finishing in the background notifies until it is read, and its notification opens it',
    (tester) async {
      final remote = await launch(tester);
      goToBackground(tester);

      remote.demo.agent('zorg-watch')
        ..['state'] = 'idle'
        ..['unread'] = true;
      await remote.sendState(tester);
      expect(
        remote.notifier.shown.values.single.title,
        'Zorg · Claude 1 finished',
      );

      goToForeground(tester);
      remote.notifier.open('zorg-watch');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Claude 1'), findsOneWidget);

      remote.demo.agent('zorg-watch')['unread'] = false;
      await remote.sendState(tester);
      expect(remote.notifier.shown, isEmpty);
    },
  );

  testWidgets('nothing notifies while the app is in the foreground', (
    tester,
  ) async {
    final remote = await launch(tester);
    remote.demo.agent('zorg-review')['state'] = 'waiting_for_permission';
    await remote.sendState(tester);

    expect(remote.notifier.shown, isEmpty);
  });

  testWidgets('stopping the sync removes the notifications', (tester) async {
    final remote = await launch(tester);
    goToBackground(tester);
    remote.demo.agent('zorg-review')['state'] = 'waiting_for_permission';
    await remote.sendState(tester);
    expect(remote.notifier.shown, isNotEmpty);

    remote.session.stopSync();
    await tester.pump();
    expect(remote.notifier.shown, isEmpty);
  });
}
