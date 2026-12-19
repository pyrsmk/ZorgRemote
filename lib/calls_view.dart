import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'calls.dart';
import 'session.dart';
import 'theme.dart';

class CallsIndicator extends StatelessWidget {
  const CallsIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    final waiting = waitingCalls(session).length;
    return IconButton(
      tooltip: 'Calls to Zorg',
      style: IconButton.styleFrom(
        fixedSize: const Size(32, 48),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (_) => const CallsSheet(),
      ),
      icon: Badge(
        isLabelVisible: waiting > 0,
        backgroundColor: colors.peach,
        textColor: colors.crust,
        label: Text('$waiting'),
        child: Icon(
          session.reachable ? LucideIcons.wifi : LucideIcons.wifiOff,
          size: 20,
          color: session.reachable ? colors.overlay1 : colors.red,
        ),
      ),
    );
  }
}

List<Call> waitingCalls(ZorgSession session) =>
    session.calls.calls.where((call) => !call.answered).toList();

class CallsSheet extends StatelessWidget {
  const CallsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    final waiting = waitingCalls(session);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text(
                'Calls to Zorg',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                session.reachable
                    ? 'Connected to Zorg'
                    : 'Waiting for Zorg to send them',
                style: TextStyle(color: colors.subtext0),
              ),
            ),
            if (waiting.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Text(
                  'Nothing waits for Zorg.',
                  style: TextStyle(color: colors.overlay1),
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    for (final call in waiting)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                        ),
                        leading: Icon(
                          LucideIcons.hourglass,
                          color: colors.overlay1,
                        ),
                        title: Text(
                          describeCall(session, call),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          TimeOfDay.fromDateTime(call.queuedAt).format(context),
                          style: TextStyle(color: colors.subtext0),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String describeCall(ZorgSession session, Call call) {
  final arguments = call.arguments;
  final agent = switch (arguments['agent']) {
    final String id => session.agent(id)?.label ?? 'an agent',
    _ => 'an agent',
  };
  final list = switch ((arguments['workspace'], arguments['list'])) {
    (final String workspace, final int id) =>
      session.taskList(workspace, id)?.name ?? 'a task list',
    _ => 'a task list',
  };
  String quoted(Object? text) => '“$text”';
  return switch (call.command) {
    'start_agent' =>
      'Start an agent in ${session.workspaceName(arguments['workspace'] as String)}',
    'close_agent' => 'Close $agent',
    'mark_read' => 'Mark $agent read',
    'send' when (arguments['text'] as String).isEmpty =>
      'Send ${call.files.length} files to $agent',
    'send' => 'Send ${quoted(arguments['text'])} to $agent',
    'stop' => 'Stop $agent',
    'compact' => 'Compact $agent',
    'clear' => 'Clear $agent',
    'effort' => 'Set the effort of $agent to ${arguments['level']}',
    'ultracode' =>
      'Turn ultracode ${arguments['on'] == true ? 'on' : 'off'} for $agent',
    'answer' => 'Answer $agent',
    'create_task_list' => 'Create the task list ${quoted(arguments['name'])}',
    'rename_task_list' => 'Rename $list to ${quoted(arguments['name'])}',
    'delete_task_list' => 'Delete $list',
    'add_task' => 'Add ${quoted(arguments['text'])} to $list',
    'edit_task' => 'Edit a task of $list',
    'set_task_done' =>
      arguments['done'] == true
          ? 'Check a task of $list'
          : 'Uncheck a task of $list',
    'delete_task' => 'Delete a task of $list',
    _ => call.command,
  };
}
