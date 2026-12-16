import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zorg_remote/demo.dart';
import 'package:zorg_remote/main.dart';
import 'package:zorg_remote/notifications.dart';
import 'package:zorg_remote/session.dart';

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

Future<ZorgSession> launch(
  WidgetTester tester, {
  bool syncing = true,
  FakeNotifier? notifier,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final session = demoSession()..syncing = syncing;
  addTearDown(session.dispose);
  await tester.pumpWidget(
    ZorgRemoteApp(session: session, notifier: notifier ?? FakeNotifier()),
  );
  return session;
}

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

Finder tileOf(String name) => find.ancestor(
  of: find.textContaining(name, findRichText: true),
  matching: find.byType(ListTile),
);

void main() {
  testWidgets(
    'nothing shows until syncing starts, and stopping it hides everything',
    (tester) async {
      await launch(tester, syncing: false);
      expect(find.text('Activity'), findsNothing);

      await tester.tap(find.text('Start syncing'));
      await tester.pumpAndSettle();
      expect(find.text('Activity'), findsWidgets);

      await tester.tap(find.byTooltip('Stop syncing'));
      await tester.pumpAndSettle();
      expect(find.text('Start syncing'), findsOneWidget);
    },
  );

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
    ]);
  });

  testWidgets('opening a finished agent marks it read', (tester) async {
    final session = await launch(tester);
    await tester.tap(tileOf('Docs'));
    await tester.pumpAndSettle();

    expect(session.agent('zorg-docs')!.unread, isFalse);
  });

  testWidgets(
    'answering a permission sets the agent to work, and stop interrupts it',
    (tester) async {
      final session = await launch(tester);
      await tester.tap(tileOf('Claude 2'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Stop'), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Yes'));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byTooltip('Stop'), findsOneWidget);

      await tester.tap(find.byTooltip('Stop'));
      await tester.pump();
      expect(find.text('Interrupted'), findsOneWidget);
      expect(session.agent('zorg-tests')!.isBusy, isFalse);
    },
  );

  testWidgets(
    'a message sent to an idle agent asks for a permission, then gets its reply',
    (tester) async {
      await launch(tester);
      await tester.tap(tileOf('Review'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Check the docs too');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(find.text('Check the docs too'), findsOneWidget);
      expect(find.byTooltip('Stop'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Run the tests?'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Yes'));
      await tester.pump(const Duration(seconds: 2));
      expect(
        find.text('Done. This is a demo reply from Zorg Remote.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Send'), findsOneWidget);
    },
  );

  testWidgets('closing a busy agent asks first, an idle one closes at once', (
    tester,
  ) async {
    final session = await launch(tester);
    await tester.tap(
      find.descendant(of: tileOf('Claude 1'), matching: find.byTooltip('More')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.text('Close “Claude 1”?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(session.agent('zorg-watch'), isNotNull);

    await tester.tap(
      find.descendant(of: tileOf('Review'), matching: find.byTooltip('More')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(session.agent('zorg-review'), isNull);
  });

  testWidgets(
    'a workspace starts agents and closes, asking first while an agent works',
    (tester) async {
      final session = await launch(tester);
      await tester.tap(find.text('Workspaces'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blog'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('New agent'));
      await tester.pumpAndSettle();
      expect(find.text('Claude 1'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(AppBar, 'Blog'),
          matching: find.byTooltip('More'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Close “Blog”?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Close'));
      await tester.pumpAndSettle();

      expect(session.workspace('blog'), isNull);
      expect(session.agentsOf('blog'), isEmpty);
      expect(find.text('Workspaces'), findsWidgets);
    },
  );

  testWidgets('an agent can be renamed from its screen', (tester) async {
    final session = await launch(tester);
    await tester.tap(tileOf('Review'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Reviewer');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(session.agent('zorg-review')!.name, 'Reviewer');
    expect(find.text('Reviewer'), findsOneWidget);
  });

  testWidgets(
    'without contact with Zorg, the last state shows but nothing can act',
    (tester) async {
      final session = await launch(tester);
      session.lostContact(DateTime(2026, 11, 30, 14, 32));
      await tester.pump();
      expect(find.text('Zorg unreachable since 2:32 PM'), findsOneWidget);

      await tester.tap(tileOf('Claude 2'));
      await tester.pumpAndSettle();
      final yes = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Yes'),
      );
      expect(yes.onPressed, isNull);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      session.regainedContact();
      await tester.pump();
      expect(find.textContaining('unreachable'), findsNothing);
    },
  );

  testWidgets('a workspace shows its projects with their branch', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.text('Workspaces'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();

    expect(find.text('~/Dev/blog'), findsOneWidget);
    expect(find.text('draft/zorg-remote'), findsOneWidget);
    expect(find.text('~/Documents/notes'), findsOneWidget);
    expect(find.byTooltip('New agent'), findsNothing);
  });

  testWidgets('tasks are added, checked, edited and deleted', (tester) async {
    final session = await launch(tester);
    await tester.tap(find.text('Workspaces'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zorg Remote'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    expect(find.text('1 open · 1 done'), findsOneWidget);
    await tester.tap(find.text('Launch'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Notify the waiting agents');
    await tester.pump();
    await tester.tap(find.byTooltip('Add'));
    await tester.pump();
    final list = session.taskList('remote-launch')!;
    expect(list.open.map((task) => task.text), [
      'Notify the waiting agents',
      'Pair with Zorg by a QR code.',
    ]);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(list.open.map((task) => task.text), [
      'Pair with Zorg by a QR code.',
    ]);
    expect(list.done.map((task) => task.text), [
      'Notify the waiting agents',
      'Adapt the Catppuccin themes.',
    ]);

    await tester.tap(find.text('Pair with Zorg by a QR code.'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Pair by a QR code');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(list.open.single.text, 'Pair by a QR code');

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Pair by a QR code'),
        matching: find.byTooltip('More'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(list.open, isEmpty);
  });

  testWidgets(
    'task lists are created, renamed and deleted after a confirmation',
    (tester) async {
      final session = await launch(tester);
      await tester.tap(find.text('Workspaces'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blog'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.text('No task list'), findsOneWidget);

      await tester.tap(find.byTooltip('New task list'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Posts');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.text('No task'), findsOneWidget);

      await tester.tap(find.text('Posts'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Drafts');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(session.taskListsOf('blog').single.name, 'Drafts');

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete “Drafts”?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(session.taskListsOf('blog'), isEmpty);
      expect(find.text('No task list'), findsOneWidget);
    },
  );

  testWidgets(
    'in the background, a permission request notifies, and the notification opens its card until answered',
    (tester) async {
      final notifier = FakeNotifier();
      final session = await launch(tester, notifier: notifier);
      expect(notifier.permissionRequested, isTrue);
      goToBackground(tester);

      session.send('zorg-review', 'Check the docs too');
      await tester.pump(const Duration(seconds: 2));
      expect(notifier.shown.values.single, (
        title: 'Zorg · Review asks for a permission',
        body: 'Run the tests?',
        agentId: 'zorg-review',
      ));

      goToForeground(tester);
      notifier.open('zorg-review');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Yes'));
      await tester.pump();
      expect(notifier.shown, isEmpty);
    },
  );

  testWidgets(
    'an agent finishing in the background notifies until it is read',
    (tester) async {
      final notifier = FakeNotifier();
      final session = await launch(tester, notifier: notifier);
      await tester.tap(tileOf('Claude 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Yes'));
      await tester.pageBack();
      await tester.pump();
      goToBackground(tester);

      await tester.pump(const Duration(seconds: 2));
      expect(notifier.shown.values.single.title, 'Zorg · Claude 2 finished');

      session.markRead('zorg-tests');
      await tester.pump();
      expect(notifier.shown, isEmpty);
    },
  );

  testWidgets('nothing notifies while the app is in the foreground', (
    tester,
  ) async {
    final notifier = FakeNotifier();
    final session = await launch(tester, notifier: notifier);

    session.send('zorg-review', 'Check the docs too');
    await tester.pump(const Duration(seconds: 2));

    expect(session.agent('zorg-review')!.isWaiting, isTrue);
    expect(notifier.shown, isEmpty);
  });

  testWidgets('stopping the sync removes the notifications', (tester) async {
    final notifier = FakeNotifier();
    final session = await launch(tester, notifier: notifier);
    goToBackground(tester);
    session.send('zorg-review', 'Check the docs too');
    await tester.pump(const Duration(seconds: 2));
    expect(notifier.shown, isNotEmpty);

    session.stopSync();
    await tester.pump();
    expect(notifier.shown, isEmpty);
  });
}
