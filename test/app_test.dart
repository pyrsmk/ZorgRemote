import 'dart:async';
import 'dart:io';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zorg_remote/agent_screen.dart';
import 'package:zorg_remote/calls.dart';
import 'package:zorg_remote/effort_sheet.dart';
import 'package:zorg_remote/files.dart';
import 'package:zorg_remote/main.dart';
import 'package:zorg_remote/notifications.dart';
import 'package:zorg_remote/protocol.dart';
import 'package:zorg_remote/push.dart';
import 'package:zorg_remote/request_card.dart';
import 'package:zorg_remote/session.dart';
import 'package:zorg_remote/spinner.dart';
import 'package:zorg_remote/theme.dart';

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

class FakePush implements PushTarget {
  final _changes = StreamController<String>.broadcast(sync: true);

  @override
  String? current;

  @override
  Stream<String> get changes => _changes.stream;

  void register(String target) {
    current = target;
    _changes.add(target);
  }
}

class Remote {
  Remote(this.demo, this.zorg, this.notifier);

  late final ZorgSession session;
  late final RemoteFiles files;
  final platform = FakeFilePlatform();
  final DemoState demo;
  final FakeZorg zorg;
  final FakeNotifier notifier;
  final push = FakePush();
  Pairing? stored = testPairing;
  List<String>? storedOpen;
  String? storedCommand;
  QueuedCalls? storedCalls;

  FakeConnection get zorgSide => zorg.last;

  Future<void> sendState(WidgetTester tester) async {
    zorgSide.receive(demo.frame());
    await tester.pump();
  }
}

Future<Remote> launch(
  WidgetTester tester, {
  bool greeted = true,
  Pairing? pairing = testPairing,
  QueuedCalls queued = const QueuedCalls(),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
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
    storeCalls: (queued) async => remote.storedCalls = queued,
    queued: queued,
    push: remote.push,
  );
  addTearDown(session.dispose);
  final directory = Directory.systemTemp.createTempSync('zorg_remote_files');
  addTearDown(() => directory.deleteSync(recursive: true));
  remote.files = RemoteFiles(
    session: session,
    directory: directory,
    platform: remote.platform,
  );
  session.uploader = remote.files;
  await tester.pumpWidget(
    ZorgRemoteApp(session: session, notifier: notifier, files: remote.files),
  );
  await tester.pump();
  if (pairing != null && greeted) await remote.sendState(tester);
  return remote;
}

Finder agentTile(String id) => find.byKey(ValueKey(id));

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

Finder navigation(String destination) => find.byWidgetPredicate(
  (widget) => widget is NavigationDestination && widget.label == destination,
);

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(navigation('Settings'));
  await tester.pumpAndSettle();
}

Future<void> openTodos(WidgetTester tester) async {
  await tester.tap(navigation('Todos'));
  await tester.pumpAndSettle();
}

Finder headerOf(String workspace) => find.ancestor(
  of: find.text(workspace.toUpperCase()),
  matching: find.byType(Row),
);

Future<void> startAgentIn(WidgetTester tester, String workspace) async {
  await tester.tap(find.byTooltip('New agent'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(workspace),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a phone without pairing offers to scan the QR code of Zorg', (
    tester,
  ) async {
    final remote = await launch(tester, pairing: null);

    expect(find.text('Scan the QR code'), findsOneWidget);
    expect(remote.zorg.connections, isEmpty);
  });

  testWidgets(
    'a paired phone says hello with the token of the pairing at once, unpairing forgets it',
    (tester) async {
      final remote = await launch(tester, greeted: false);
      expect(
        remote.zorgSide.sent.first,
        helloFrame('secret', ['zorg', 'remote', 'blog', 'notes']),
      );
      expect(remote.zorgSide.sent.first['version'], 6);
      expect(find.text('Connecting to Zorg…'), findsWidgets);

      await remote.sendState(tester);
      expect(find.text('Connecting to Zorg…'), findsNothing);
      expect(find.text('Agents'), findsWidgets);

      await openSettings(tester);
      await tester.tap(find.text('Unpair'));
      await tester.pumpAndSettle();
      expect(remote.zorgSide.closed, isFalse);
      await tester.tap(find.widgetWithText(TextButton, 'Unpair'));
      await tester.pumpAndSettle();
      expect(remote.zorgSide.closed, isTrue);
      expect(remote.session.pairing, isNull);
      expect(remote.stored, isNull);
      expect(find.text('Scan the QR code'), findsOneWidget);
    },
  );

  testWidgets('a pairing Zorg refuses is forgotten, with the reason', (
    tester,
  ) async {
    final remote = await launch(tester, greeted: false);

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

  testWidgets(
    'the agents of the open workspaces come alphabetically, named after their workspace',
    (tester) async {
      await launch(tester);
      final names = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map(
            (tile) =>
                ((((tile.title! as Row).children.first as Expanded).child)
                        as Text)
                    .data,
          )
          .toList();

      expect(names, [
        'Blog',
        'Notes',
        'Zorg',
        'Zorg',
        'Zorg',
        'Zorg',
        'Zorg Remote',
        'Zorg Remote',
      ]);
    },
  );

  testWidgets('opening a finished agent marks it read once', (tester) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-docs'));
    await tester.pumpAndSettle();

    expect(remote.zorgSide.commands, [
      commandFrame(0, 'watch_agent', {'agent': 'zorg-docs'}),
      commandFrame(1, 'mark_read', {'agent': 'zorg-docs'}),
    ]);

    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    remote.demo.agent('zorg-docs')['unread'] = false;
    await remote.sendState(tester);
    expect(remote.session.agent('zorg-docs')!.unread, isFalse);
    expect(remote.zorgSide.commands, hasLength(2));
  });

  testWidgets('the usage of the plan shows what Zorg last learned', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(navigation('Usage'));
    await tester.pumpAndSettle();
    expect(find.text('No usage yet'), findsOneWidget);

    final now = DateTime.now();
    int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
    remote.demo.usage = {
      'five_hour': {
        'used_percentage': 42,
        'resets_at': seconds(
          now.add(const Duration(hours: 2, minutes: 14, seconds: 30)),
        ),
      },
      'seven_day': {
        'used_percentage': 91,
        'resets_at': seconds(now.subtract(const Duration(minutes: 5))),
      },
      'updated_at': seconds(now.subtract(const Duration(minutes: 3))),
    };
    await remote.sendState(tester);
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('Resets in 2 h 14 min'), findsOneWidget);
    expect(find.text('91%'), findsNothing);
    expect(find.textContaining('Reset at '), findsOneWidget);
    expect(find.text('Updated 3 min ago'), findsOneWidget);

    remote.demo.usage = {
      'five_hour': null,
      'seven_day': {
        'used_percentage': 91,
        'resets_at': seconds(now.add(const Duration(days: 3))),
      },
      'updated_at': seconds(now),
    };
    await remote.sendState(tester);
    expect(find.text('Not known yet'), findsOneWidget);
    expect(find.text('91%'), findsOneWidget);
    expect(find.text('Updated just now'), findsOneWidget);
  });

  testWidgets('sending a message brings the thread back to its end', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        for (var index = 0; index < 40; index++)
          assistantEntry('a$index', 'Answer number $index'),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 1500));
    await tester.pumpAndSettle();
    final thread = tester.widget<ListView>(find.byType(ListView));
    expect(thread.controller!.offset, greaterThan(0));

    await tester.enterText(find.byType(TextField), 'Go on');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(thread.controller!.offset, 0);
  });

  testWidgets('the effort of an agent is set from its menu', (tester) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Effort'));
    await tester.pumpAndSettle();
    expect(find.text('xhigh'), findsOneWidget);
    await tester.tap(find.text('high'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'effort',
      'agent': 'zorg-review',
      'level': 'high',
    });
    expect(find.text('xhigh'), findsNothing);
  });

  testWidgets('the effort sheet marks the current level', (tester) async {
    await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Effort'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithIcon(ListTile, LucideIcons.circleCheck),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byIcon(LucideIcons.circleCheck),
        matching: find.widgetWithText(ListTile, 'high'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'ultracode is switched from the effort sheet, which glows with it',
    (tester) async {
      final remote = await launch(tester);
      await tester.tap(agentTile('zorg-review'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Effort'));
      await tester.pumpAndSettle();
      expect(find.byType(Rainbow), findsNothing);
      bool switched() => tester.widget<Switch>(find.byType(Switch)).value;

      await tester.tap(find.text('Ultracode'));
      await tester.pumpAndSettle();
      expect(switched(), isTrue);
      expect(find.byType(Rainbow), findsOneWidget);
      final on = remote.zorgSide.lastCommand;
      expect(on, {
        ...on,
        'command': 'ultracode',
        'agent': 'zorg-review',
        'on': true,
      });

      await tester.tap(find.text('Ultracode'));
      await tester.pumpAndSettle();
      expect(switched(), isFalse);
      expect(find.byType(Rainbow), findsNothing);
      expect(remote.zorgSide.lastCommand, on, reason: 'one call at a time');

      remote.zorgSide.answer(on);
      await tester.pumpAndSettle();
      final off = remote.zorgSide.lastCommand;
      expect(off, {...off, 'command': 'ultracode', 'on': false});
      remote.zorgSide.answer(off);
      await tester.pumpAndSettle();
      expect(switched(), isFalse);
      expect(
        remote.session.calls.calls.where((call) => !call.answered),
        isEmpty,
      );
    },
  );

  testWidgets('the title of an agent shows its state icon', (tester) async {
    await launch(tester);
    await tester.tap(agentTile('zorg-watch'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(ZorgSpinner),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the title of an agent gives its model and effort', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Opus 5.5 · high'),
      ),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Opus 5.5 · high'), findsNothing);
  });

  testWidgets('the way back shows a dot while another agent has finished', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    final news = find.descendant(
      of: find.byTooltip('Back'),
      matching: find.byType(ZorgDot),
    );
    expect(news, findsOneWidget);

    remote.demo.agent('zorg-docs')['unread'] = false;
    await remote.sendState(tester);
    expect(news, findsNothing);
  });

  testWidgets('a sent message reads at the size it was written', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(
      threadFrame('zorg-review', [userEntry('u1', 'Review the parser')]),
    );
    await tester.pumpAndSettle();
    double size(Finder field) => tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .style
        .fontSize!;
    expect(
      size(find.widgetWithText(SelectableText, 'Review the parser')),
      size(find.byType(TextField)),
    );
  });

  testWidgets('an agent shows the thread Zorg sends, while it is open', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'watch_agent',
      'agent': 'zorg-review',
    });
    expect(find.text('Loading the conversation…'), findsOneWidget);

    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        userEntry('u1', 'Review the parser'),
        assistantEntry('a1', 'The parser is **fine**.'),
        toolEntry('t1', 'Bash', 'cargo test'),
      ], truncated: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review the parser'), findsOneWidget);
    expect(
      find.textContaining('The parser is', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('cargo test', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Earlier messages are not shown'), findsOneWidget);

    remote.zorgSide
      ..receive(
        threadFrame('zorg-other', [assistantEntry('x', 'Not this agent')]),
      )
      ..receive(
        threadFrame('zorg-review', [
          assistantEntry('a1', 'The parser is **fine**.'),
          assistantEntry('a2', 'Done.'),
        ], reset: false),
      );
    await tester.pumpAndSettle();
    expect(find.textContaining('Done.', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('The parser is', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Not this agent', findRichText: true),
      findsNothing,
    );

    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        toolEntry('t1', 'Bash', 'cargo test --all', error: true),
      ], reset: false),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('cargo test --all', findRichText: true),
      findsOneWidget,
    );
    expect(remote.session.thread('zorg-review')!.entries.first.id, 'u1');
    final tool = remote.session.thread('zorg-review')!.entries[2];
    expect(tool.id, 't1');
    expect(tool.error, isTrue);
    expect(remote.session.thread('zorg-review')!.entries, hasLength(4));

    remote.zorgSide.receive(
      threadFrame('zorg-review', [userEntry('u9', 'After a clear')]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review the parser'), findsNothing);
    expect(find.text('After a clear'), findsOneWidget);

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
    expect(find.text('Check the docs too'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Check the docs too'),
        matching: find.byType(Opacity),
      ),
      findsOneWidget,
    );

    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        userEntry('u10', 'Check the docs too'),
      ], reset: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('Check the docs too'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Check the docs too'),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );

    remote.demo.agent('zorg-review')['state'] = 'working';
    await remote.sendState(tester);
    expect(find.byTooltip('Send'), findsNothing);
    await tester.enterText(find.byType(TextField), 'And the README');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand['text'], 'And the README');
    expect(find.text('And the README'), findsOneWidget);
    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    await tester.pump();
    await tester.tap(find.byTooltip('Stop'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand['command'], 'stop');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'watch_agent',
      'agent': null,
    });
  });

  testWidgets('a working agent stacks its commands and tool calls', (
    tester,
  ) async {
    final remote = await launch(tester);
    remote.demo.agent('zorg-review')['state'] = 'working';
    await remote.sendState(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        userEntry('u1', 'Ship it'),
        toolEntry('t1', 'Bash', 'cargo build'),
        toolEntry('t2', 'Bash', 'cargo test'),
        toolEntry('t3', 'Read', 'src/main.rs'),
        toolEntry('t4', 'mcp__zorg__list_layout', ''),
      ]),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('2 commands run', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('cargo test', findRichText: true), findsNothing);
    expect(
      find.textContaining('src/main.rs', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Working…'), findsOneWidget);

    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        toolEntry('t5', 'mcp__zorg__open_file', 'lib.rs'),
      ], reset: false),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Tools  2 calls', findRichText: true),
      findsOneWidget,
    );

    remote.demo.agent('zorg-review')['state'] = 'idle';
    await remote.sendState(tester);
    expect(find.text('Working…'), findsNothing);
  });

  testWidgets(
    'a stack of commands shows in red only when its last one failed',
    (tester) async {
      final remote = await launch(tester);
      await tester.tap(agentTile('zorg-review'));
      await tester.pumpAndSettle();
      remote.zorgSide.receive(
        threadFrame('zorg-review', [
          toolEntry('t1', 'Bash', 'cargo build', error: true),
          toolEntry('t2', 'Bash', 'cargo build'),
        ]),
      );
      await tester.pumpAndSettle();
      final colors = Catppuccin.of(tester.element(find.byType(AgentScreen)));
      Color? iconColor() =>
          tester.widget<Icon>(find.byIcon(LucideIcons.squareTerminal)).color;
      expect(iconColor(), colors.overlay1);

      remote.zorgSide.receive(
        threadFrame('zorg-review', [
          toolEntry('t3', 'Bash', 'cargo test', error: true),
        ], reset: false),
      );
      await tester.pumpAndSettle();
      expect(iconColor(), colors.red);
    },
  );

  testWidgets('an open agent is watched again after a reconnection', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.drop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(remote.zorg.connections, hasLength(2));

    await remote.sendState(tester);
    expect(remote.zorgSide.commands.single, {
      ...remote.zorgSide.commands.single,
      'command': 'watch_agent',
      'agent': 'zorg-review',
    });
  });

  testWidgets('a permission the agent asks for is answered from its card', (
    tester,
  ) async {
    final remote = await launch(tester);
    remote.demo.agent('zorg-review')
      ..['state'] = 'waiting_for_permission'
      ..['request'] = {
        'kind': 'permission',
        'id': 'toolu_rm',
        'tool': 'Bash',
        'summary': 'rm -rf build',
        'options': ['Yes', "Yes, and don't ask again", 'No'],
      };
    await remote.sendState(tester);
    expect(
      find.descendant(
        of: agentTile('zorg-review'),
        matching: find.text('Bash: rm -rf build'),
      ),
      findsOneWidget,
    );

    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(threadFrame('zorg-review', []));
    await tester.pumpAndSettle();
    expect(find.text('Allow Bash?'), findsOneWidget);
    expect(find.text('rm -rf build'), findsOneWidget);

    await tester.tap(find.text('No'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'answer',
      'agent': 'zorg-review',
      'request': 'toolu_rm',
      'choice': 2,
    });
    expect(find.text('Allow Bash?'), findsNothing);
    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    await tester.pump();
    expect(find.text('Allow Bash?'), findsNothing);
  });

  testWidgets('a question shows in indigo, its own-words field at its size', (
    tester,
  ) async {
    final remote = await launch(tester);
    remote.demo.agent('zorg-review')
      ..['state'] = 'waiting_for_permission'
      ..['request'] = {
        'kind': 'question',
        'id': 'toolu_ask',
        'questions': [
          {
            'question': 'Which theme?',
            'multi': false,
            'options': [
              {'label': 'Latte', 'description': ''},
            ],
          },
        ],
      };
    await remote.sendState(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(threadFrame('zorg-review', []));
    await tester.pumpAndSettle();

    final card = find.byType(RequestCard);
    final border =
        (tester
                        .widget<Container>(
                          find
                              .descendant(
                                of: card,
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration!
                    as BoxDecoration)
                .border!
            as Border;
    final colors = Catppuccin.of(tester.element(card));
    expect(border.top.color, colors.indigo.withValues(alpha: 0.6));
    final question = tester
        .widget<RichText>(
          find.descendant(
            of: find.text('Which theme?'),
            matching: find.byType(RichText),
          ),
        )
        .text
        .style!
        .fontSize;
    final field = tester
        .widget<EditableText>(
          find.descendant(of: card, matching: find.byType(EditableText)),
        )
        .style
        .fontSize;
    expect(field, question);
  });

  testWidgets('questions are answered with their choices, or in words', (
    tester,
  ) async {
    final remote = await launch(tester);
    Frame question(String text, List<String> options, {bool multi = false}) => {
      'question': text,
      'multi': multi,
      'options': [
        for (final option in options)
          {'label': option, 'description': '$option, explained'},
      ],
    };
    remote.demo.agent('zorg-review')
      ..['state'] = 'waiting_for_permission'
      ..['request'] = {
        'kind': 'question',
        'id': 'toolu_ask',
        'questions': [
          question('Which theme?', ['Latte', 'Mocha']),
          question('Which parts?', ['Tabs', 'Panels', 'Menus'], multi: true),
        ],
      };
    await remote.sendState(tester);
    expect(
      find.descendant(
        of: agentTile('zorg-review'),
        matching: find.text('Question'),
      ),
      findsOneWidget,
    );
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(threadFrame('zorg-review', []));
    await tester.pumpAndSettle();
    expect(find.text('Mocha, explained'), findsOneWidget);
    expect(find.text('Which parts?'), findsNothing);

    await tester.tap(find.text('Mocha'));
    await tester.pump();
    expect(find.text('Which theme?'), findsNothing);
    await tester.tap(find.text('Menus'));
    await tester.tap(find.text('Tabs'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('Mocha'), findsOneWidget);
    expect(find.text('Tabs, Menus'), findsOneWidget);
    expect(
      find.text('Or answer the unpicked questions in your own words'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Answer'));
    await tester.tap(find.text('Answer'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'answer',
      'agent': 'zorg-review',
      'request': 'toolu_ask',
      'choices': [
        [1],
        [0, 2],
      ],
    });
    remote.zorgSide.answer(remote.zorgSide.lastCommand);

    remote.demo.agent('zorg-review')['request'] = {
      'kind': 'question',
      'id': 'toolu_ask2',
      'questions': [
        question('Which theme?', ['Latte', 'Mocha']),
        question('Which release name?', []),
      ],
    };
    await remote.sendState(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Latte'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.ensureVisible(find.text('Answer'));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField).first, 'Velvet');
    await tester.pump();
    await tester.tap(find.text('Answer'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'answer',
      'agent': 'zorg-review',
      'request': 'toolu_ask2',
      'choices': [
        [0],
        <int>[],
      ],
      'text': 'Velvet',
    });
    remote.zorgSide.answer(remote.zorgSide.lastCommand);

    remote.demo.agent('zorg-review')['request'] = {
      'kind': 'question',
      'id': 'toolu_ask3',
      'questions': [
        question('Which name?', ['Zorg', 'Zorg Remote']),
      ],
    };
    await remote.sendState(tester);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Zorg Mobile');
    await tester.pump();
    await tester.ensureVisible(find.text('Answer'));
    await tester.tap(find.text('Answer'));
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'answer',
      'agent': 'zorg-review',
      'request': 'toolu_ask3',
      'text': 'Zorg Mobile',
    });
    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    expect(remote.zorgSide.lastCommand.containsKey('choices'), isFalse);
  });

  testWidgets('files of the thread show as chips and images as thumbnails', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        assistantEntry(
          'a1',
          'Here they are.',
          files: [
            fileFrame('/tmp/shot.png', 2048, 'image/png'),
            fileFrame(
              '/tmp/ZorgRemote-0.3.0.apk',
              25 * 1024 * 1024,
              'application/vnd.android.package-archive',
            ),
          ],
        ),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('shot.png'), findsOneWidget);
    expect(
      find.textContaining('ZorgRemote-0.3.0.apk', findRichText: true),
      findsOneWidget,
    );
    expect(find.byIcon(LucideIcons.package), findsOneWidget);

    await tester.tap(find.text('shot.png'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.widgetWithText(AppBar, 'shot.png'), findsOneWidget);
    expect(remote.platform.saved, isEmpty);
  });

  testWidgets('a link of an answer opens in the app that handles it', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    remote.zorgSide.receive(
      threadFrame('zorg-review', [
        assistantEntry('a1', '[Zorg](https://github.com/pyrsmk/Zorg)'),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tapAt(
      tester.getTopLeft(find.byType(MarkdownBody)) + const Offset(10, 8),
    );
    await tester.pumpAndSettle();
    expect(remote.platform.opened, ['https://github.com/pyrsmk/Zorg']);

    remote.platform.canOpen = false;
    await tester.tapAt(
      tester.getTopLeft(find.byType(MarkdownBody)) + const Offset(10, 8),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No app opens https://github.com/pyrsmk/Zorg'),
      findsOneWidget,
    );
  });

  testWidgets('closing a busy agent asks first, an idle one closes at once', (
    tester,
  ) async {
    final remote = await launch(tester);
    await tester.longPress(agentTile('zorg-watch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.text('Close “Zorg”?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.commands, isEmpty);

    await tester.longPress(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(remote.zorgSide.lastCommand['command'], 'close_agent');
    expect(remote.zorgSide.lastCommand['agent'], 'zorg-review');
  });

  testWidgets('a new agent opens once Zorg has started it', (tester) async {
    final remote = await launch(tester);
    await startAgentIn(tester, 'Blog');
    expect(find.widgetWithText(AppBar, 'Blog'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(WaitingSpinner),
      ),
      findsOneWidget,
    );
    final start = remote.zorgSide.lastOf('start_agent');
    expect(start['workspace'], 'blog');
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(find.text('Hello'), findsOneWidget);

    remote.zorgSide.answer(start, extra: {'agent': 'blog-new'});
    await tester.pump();
    expect(remote.zorgSide.lastOf('send')['agent'], 'blog-new');
    remote.demo.agents.add(agentFrame('blog-new', 'blog', 'Claude 3'));
    await remote.sendState(tester);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Blog'), findsOneWidget);
    expect(remote.zorgSide.lastOf('watch_agent')['agent'], 'blog-new');
    remote.zorgSide.answer(remote.zorgSide.lastOf('send'));
    await tester.pumpAndSettle();
    expect(find.byType(WaitingSpinner), findsNothing);
  });

  testWidgets(
    'a new agent in a workspace of Zorg opens that workspace on the phone',
    (tester) async {
      final remote = await launch(tester);
      await tester.tap(find.byTooltip('New agent'));
      await tester.pumpAndSettle();
      expect(find.text('~/Dev/site'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Blog'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Website'));
      await tester.pumpAndSettle();
      final setOpen = remote.zorgSide.lastOf('set_open');
      expect(setOpen['workspaces'], [
        'zorg',
        'remote',
        'blog',
        'notes',
        'site',
      ]);
      final start = remote.zorgSide.lastOf('start_agent');
      expect(start['workspace'], 'site');
      expect(remote.storedOpen, ['zorg', 'remote', 'blog', 'notes', 'site']);

      remote.zorgSide.answer(setOpen);
      remote.zorgSide.answer(start, extra: {'agent': 'site-new'});
      remote.demo.open.add('site');
      remote.demo.agents.add(agentFrame('site-new', 'site', 'Claude 1'));
      await remote.sendState(tester);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Website'), findsOneWidget);
    },
  );

  testWidgets('closing a workspace only removes it from the phone, at once', (
    tester,
  ) async {
    final remote = await launch(tester);
    await openTodos(tester);

    await tester.longPress(headerOf('Blog'));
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
      find.descendant(
        of: agentTile('notes-sort'),
        matching: find.text('Asleep'),
      ),
      findsOneWidget,
    );

    await tester.tap(agentTile('notes-sort'));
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

    await tester.tap(navigation('Agents'));
    await tester.pumpAndSettle();
    await startAgentIn(tester, 'Blog');
    expect(remote.zorgSide.lastOf('start_agent'), {
      ...remote.zorgSide.lastOf('start_agent'),
      'workspace': 'blog',
      'agent_command': 'perso',
    });
  });

  testWidgets('an error of Zorg shows to the user', (tester) async {
    final remote = await launch(tester);
    await tester.longPress(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(agentTile('zorg-review'), findsNothing);

    remote.zorgSide.answer(
      remote.zorgSide.lastCommand,
      error: 'This terminal is closed.',
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('This terminal is closed.'), findsOneWidget);
    expect(agentTile('zorg-review'), findsOneWidget);
  });

  testWidgets(
    'the calls waiting for Zorg are kept on the phone and listed from the title bar',
    (tester) async {
      final remote = await launch(
        tester,
        queued: QueuedCalls(
          calls: [
            Call(
              id: 'saved-1',
              command: 'send',
              arguments: {'agent': 'remote-theme', 'text': 'Saved before'},
            ),
            Call(
              id: 'saved-2',
              command: 'effort',
              arguments: {'agent': 'remote-theme', 'level': 'max'},
            ),
          ],
        ),
      );
      expect(remote.zorgSide.lastOf('send')['text'], 'Saved before');
      expect(remote.zorgSide.calls.last, 'saved-1');
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Calls to Zorg'));
      await tester.pumpAndSettle();
      final label = remote.session.agent('remote-theme')!.label;
      expect(find.text('Send “Saved before” to $label'), findsOneWidget);
      expect(find.text('Set the effort of $label to max'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      await tester.tap(agentTile('remote-theme'));
      await tester.pumpAndSettle();
      expect(find.text('Saved before'), findsOneWidget);
      expect(remote.session.agent('remote-theme')!.effort, 'max');

      remote.zorgSide.answer(remote.zorgSide.lastOf('send'));
      await tester.pump();
      expect(remote.zorgSide.calls.last, 'saved-2');
      expect(remote.storedCalls!.calls.map((call) => call.id), ['saved-2']);
    },
  );

  testWidgets(
    'a lost connection keeps the last state, queues the calls and sends them once back',
    (tester) async {
      final remote = await launch(tester);
      await tester.tap(agentTile('remote-theme'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Before the cut');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      final first = remote.zorgSide.lastOf('send');
      final call = remote.zorgSide.calls.last;
      expect(call, isNotNull);

      remote.zorg.reachable = false;
      remote.zorgSide.drop();
      await tester.pump();
      expect(find.textContaining('Zorg unreachable since'), findsOneWidget);
      expect(find.byIcon(LucideIcons.wifiOff), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).enabled,
        isNot(false),
      );

      await tester.enterText(find.byType(TextField), 'During the cut');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(find.text('Before the cut'), findsOneWidget);
      expect(find.text('During the cut'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(WaitingSpinner),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsOneWidget,
      );
      expect(remote.storedCalls!.calls, hasLength(2));

      await tester.pump(const Duration(seconds: 1));
      expect(remote.zorg.connections, hasLength(1));
      remote.zorg.reachable = true;
      await tester.pump(const Duration(seconds: 2));
      expect(remote.zorg.connections, hasLength(2));
      expect(remote.zorgSide.sent.first['type'], 'hello');
      await remote.sendState(tester);
      expect(find.textContaining('unreachable'), findsNothing);

      final again = remote.zorgSide.lastOf('send');
      expect(again['text'], first['text']);
      expect(remote.zorgSide.calls.last, call, reason: 'the same call');
      remote.zorgSide.answer(again);
      await tester.pump();
      expect(remote.zorgSide.lastOf('send')['text'], 'During the cut');
      remote.zorgSide.answer(remote.zorgSide.lastOf('send'));
      await tester.pump();
      expect(find.byType(Badge), findsWidgets);
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsNothing,
      );
      expect(remote.storedCalls!.calls, isEmpty);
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

  testWidgets('the todos come by workspace in alphabetical order', (
    tester,
  ) async {
    await launch(tester);
    await openTodos(tester);
    final names = ['BLOG', 'NOTES', 'ZORG', 'ZORG REMOTE'];
    final tops = [
      for (final name in names) tester.getTopLeft(find.text(name)).dy,
    ];
    expect(tops, [...tops]..sort());
  });

  testWidgets('tasks are added, checked, edited and deleted through Zorg', (
    tester,
  ) async {
    final remote = await launch(tester);
    await openTodos(tester);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Launch'),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Launch'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Notify the agents');
    await tester.pump();
    await tester.tap(find.byTooltip('Add'));
    await tester.pump();
    final notify = remote.zorgSide.lastCommand;
    expect(notify, {
      ...notify,
      'command': 'add_task',
      'workspace': 'remote',
      'list': 1,
      'text': 'Notify the agents',
    });
    expect(find.text('Notify the agents'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Ping Zorg');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.text('Ping Zorg'), findsOneWidget);
    expect(remote.zorgSide.lastCommand, notify, reason: 'one call at a time');
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    expect(
      tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus,
      isTrue,
    );

    await tester.tap(find.text('Ping Zorg'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Ping Zorg twice');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Ping Zorg twice'), findsOneWidget);

    remote.zorgSide.answer(notify, extra: {'task': 10});
    await tester.pump();
    final ping = remote.zorgSide.lastCommand;
    expect(ping['text'], 'Ping Zorg');
    remote.zorgSide.answer(ping, extra: {'task': 11});
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'edit_task',
      'task': 11,
      'text': 'Ping Zorg twice',
    });
    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    await tester.pump();

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Pair with Zorg by a QR code.'),
        matching: find.byType(Checkbox),
      ),
    );
    await tester.pump();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'set_task_done',
      'task': 1,
      'done': true,
    });
    expect(
      tester
          .widget<Checkbox>(
            find.descendant(
              of: find.widgetWithText(ListTile, 'Pair with Zorg by a QR code.'),
              matching: find.byType(Checkbox),
            ),
          )
          .value,
      isTrue,
    );
    remote.zorgSide.answer(remote.zorgSide.lastCommand);
    await tester.pump();

    await tester.longPress(
      find.widgetWithText(ListTile, 'Adapt the Catppuccin themes.'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand, {
      ...remote.zorgSide.lastCommand,
      'command': 'delete_task',
      'task': 2,
    });
    expect(find.text('Adapt the Catppuccin themes.'), findsNothing);
  });

  testWidgets('a new task list opens at once, and deleting one asks first', (
    tester,
  ) async {
    final remote = await launch(tester);
    await openTodos(tester);
    expect(find.text('No task list'), findsNWidgets(2));

    await tester.tap(
      find.descendant(
        of: headerOf('Blog'),
        matching: find.byTooltip('New task list'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Posts');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(remote.zorgSide.lastCommand['command'], 'create_task_list');
    expect(find.widgetWithText(AppBar, 'Posts'), findsOneWidget);
    expect(find.text('No task'), findsOneWidget);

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
  });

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
    'an agent stopped on an error shows it, and notifies it in the background',
    (tester) async {
      final remote = await launch(tester);
      remote.demo.agent('zorg-review')
        ..['unread'] = true
        ..['error'] = 'API Error: Connection lost mid-response.';
      await remote.sendState(tester);
      final review = agentTile('zorg-review');
      expect(
        find.descendant(of: review, matching: find.text('Error')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: review,
          matching: find.text('API Error: Connection lost mid-response.'),
        ),
        findsOneWidget,
      );

      goToBackground(tester);
      remote.demo.agent('zorg-review').remove('error');
      remote.demo.agent('zorg-review')['unread'] = false;
      await remote.sendState(tester);
      remote.demo.agent('zorg-review')
        ..['unread'] = true
        ..['error'] = 'Agent stopped on an error';
      await remote.sendState(tester);
      expect(remote.notifier.shown.values.single, (
        title: 'Zorg · Review stopped on an error',
        body: 'Agent stopped on an error',
        agentId: 'zorg-review',
      ));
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
      expect(find.widgetWithText(AppBar, 'Zorg'), findsOneWidget);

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

  testWidgets('unpairing removes the notifications', (tester) async {
    final remote = await launch(tester);
    goToBackground(tester);
    remote.demo.agent('zorg-review')['state'] = 'waiting_for_permission';
    await remote.sendState(tester);
    expect(remote.notifier.shown, isNotEmpty);

    remote.session.unpair();
    await tester.pump();
    expect(remote.notifier.shown, isEmpty);
  });

  testWidgets(
    'the phone registers for pushes after each hello and when its target changes',
    (tester) async {
      final remote = await launch(tester, greeted: false);
      remote.push.register('fid-1');
      expect(remote.zorgSide.commands, isEmpty);

      await remote.sendState(tester);
      expect(remote.zorgSide.lastCommand, {
        ...remote.zorgSide.lastCommand,
        'command': 'register_push',
        'token': 'fid-1',
      });

      remote.push.register('fid-2');
      expect(remote.zorgSide.lastCommand['token'], 'fid-2');

      remote.zorgSide.drop();
      await tester.pump(const Duration(seconds: 1));
      await remote.sendState(tester);
      expect(remote.zorgSide.lastCommand['token'], 'fid-2');
    },
  );

  testWidgets(
    'a push shows, replaces and clears the notification of its agent',
    (tester) async {
      final remote = await launch(tester, greeted: false);
      final id = notificationId('zorg-review');
      Future<void> push(String kind, String body) => deliverPush(
        remote.notifier,
        PushMessage.fromData({
          'kind': kind,
          'agent': 'zorg-review',
          'workspace': 'zorg',
          'title': 'Zorg',
          'body': body,
        })!,
      );

      await push('needs_you', 'Review: Bash wants to run ls');
      expect(remote.notifier.shown[id]?.body, 'Review: Bash wants to run ls');
      await push('finished', 'Review: Agent finished');
      expect(remote.notifier.shown.keys, [id]);
      expect(remote.notifier.shown[id]?.title, 'Zorg');
      expect(remote.notifier.shown[id]?.agentId, 'zorg-review');
      await push('clear', '');
      expect(remote.notifier.shown, isEmpty);
      expect(PushMessage.fromData({'kind': 'other', 'agent': 'x'}), isNull);
    },
  );

  testWidgets(
    'syncing in the background replaces a pushed notification instead of adding one',
    (tester) async {
      final remote = await launch(tester, greeted: false);
      goToBackground(tester);
      await deliverPush(
        remote.notifier,
        const PushMessage(
          kind: PushKind.needsYou,
          agentId: 'zorg-review',
          title: 'Zorg',
          body: 'Review asks for a permission',
        ),
      );

      remote.demo.agent('zorg-review')['state'] = 'waiting_for_permission';
      await remote.sendState(tester);
      Iterable<String> reviewTitles() => remote.notifier.shown.values
          .where((shown) => shown.agentId == 'zorg-review')
          .map((shown) => shown.title);
      expect(reviewTitles(), ['Zorg · Review asks for a permission']);

      remote.demo.agent('zorg-review')['state'] = 'working';
      await remote.sendState(tester);
      expect(reviewTitles(), isEmpty);
    },
  );

  testWidgets(
    'tapping a notification before Zorg lists its agent opens it once listed',
    (tester) async {
      final remote = await launch(tester, greeted: false);
      remote.notifier.open('zorg-watch');
      await tester.pump();

      await remote.sendState(tester);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Zorg'), findsOneWidget);
    },
  );

  testWidgets(
    'files attached to a message are sent to Zorg, then named in the message',
    (tester) async {
      final remote = await launch(tester);
      final directory = Directory.systemTemp.createTempSync('zorg_outgoing');
      addTearDown(() => directory.deleteSync(recursive: true));
      LocalFile local(String name, String mime) {
        final file = File('${directory.path}/$name/$name')
          ..createSync(recursive: true)
          ..writeAsStringSync(name);
        return LocalFile(path: file.path, name: name, mime: mime);
      }

      remote.platform
        ..images = [local('shot.png', 'image/png')]
        ..files = [local('notes.txt', 'text/plain')];
      await tester.tap(agentTile('zorg-review'));
      await tester.pumpAndSettle();
      for (final source in ['Photos', 'Files']) {
        await tester.tap(find.byTooltip('Attach files'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(source));
        await tester.pumpAndSettle();
      }
      expect(find.widgetWithText(InputChip, 'shot.png'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'notes.txt'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Look at these');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(find.byType(InputChip), findsNothing);
      expect(find.text('Look at these\nshot.png\nnotes.txt'), findsOneWidget);
      for (final (index, name) in ['shot.png', 'notes.txt'].indexed) {
        final upload = await nextCommand(
          tester,
          remote,
          'upload_file',
          index: index,
        );
        expect(upload['name'], name);
        expect(remote.zorgSide.calls.last, endsWith('/$index/0'));
        remote.zorgSide.answer(
          upload,
          extra: {'upload': name, 'path': '/zorg/tmp/$name'},
        );
      }
      final send = await nextCommand(tester, remote, 'send');
      expect(
        send['text'],
        'Look at these\n\n/zorg/tmp/shot.png\n/zorg/tmp/notes.txt',
      );
      expect(directory.listSync(), hasLength(2));
      remote.zorgSide.answer(send);
      for (
        var tries = 0;
        tries < 100 && directory.listSync().isNotEmpty;
        tries++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(directory.listSync(), isEmpty);
    },
  );

  testWidgets('files shared to the app go to the agent chosen for them', (
    tester,
  ) async {
    final remote = await launch(tester);
    remote.platform.share([
      const LocalFile(
        path: '/cache/outgoing/1/shot.png',
        name: 'shot.png',
        mime: 'image/png',
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Send to an agent'), findsOneWidget);
    expect(find.text('shot.png'), findsOneWidget);

    await tester.tap(agentTile('zorg-review'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Zorg'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'shot.png'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Send to an agent'), findsNothing);
  });
}

Future<Frame> nextCommand(
  WidgetTester tester,
  Remote remote,
  String name, {
  int index = 0,
}) async {
  List<Frame> named() => remote.zorgSide.commands
      .where((command) => command['command'] == name)
      .toList();
  while (named().length <= index) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  return named()[index];
}
