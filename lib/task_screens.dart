import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> createTaskList(BuildContext context, String workspaceId) async {
  final session = ZorgScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final name = await askName(context, title: 'New task list', action: 'Create');
  if (name == null) return;
  final list = await session.createTaskList(workspaceId, name);
  if (list == null) return;
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => TaskListScreen.of(list)),
  );
}

Future<void> renameTaskList(BuildContext context, TaskList list) async {
  final session = ZorgScope.of(context);
  final name = await askName(
    context,
    title: 'Rename the task list',
    action: 'Rename',
    initial: list.name,
  );
  if (name != null) session.renameTaskList(list, name);
}

Future<bool> deleteTaskList(BuildContext context, TaskList list) async {
  final session = ZorgScope.of(context);
  final confirmed = await confirm(
    context,
    title: 'Delete “${list.name}”?',
    detail: 'Its tasks are deleted with it.',
    action: 'Delete',
  );
  if (confirmed) session.deleteTaskList(list);
  return confirmed;
}

class TodosScreen extends StatelessWidget {
  const TodosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    return Scaffold(
      appBar: AppBar(title: const ScreenTitle(LucideIcons.listTodo, 'Todos')),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: session.workspaces.isEmpty
                ? Center(
                    child: Text(
                      'No open workspace',
                      style: TextStyle(color: colors.subtext0),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      for (final workspace
                          in [...session.workspaces]..sort(
                            (a, b) => a.name.toLowerCase().compareTo(
                              b.name.toLowerCase(),
                            ),
                          )) ...[
                        _WorkspaceHeader(workspace),
                        for (final list in session.taskListsOf(workspace.id))
                          _TaskListTile(list),
                        if (session.taskListsOf(workspace.id).isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(28, 0, 16, 4),
                            child: Text(
                              'No task list',
                              style: TextStyle(color: colors.overlay1),
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceHeader extends StatelessWidget {
  const _WorkspaceHeader(this.workspace);

  final Workspace workspace;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    return InkWell(
      onLongPress: () => showActions(
        context,
        title: workspace.name,
        actions: {
          'New task list': (
            icon: LucideIcons.listPlus,
            run: () => createTaskList(context, workspace.id),
          ),
          'Close': (
            icon: LucideIcons.x,
            run: () => session.closeWorkspace(workspace.id),
          ),
        },
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 4, top: 20),
        child: Row(
          children: [
            Icon(LucideIcons.appWindow, size: 16, color: colors.overlay1),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                workspace.name.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: colors.sectionStyle,
              ),
            ),
            IconButton(
              tooltip: 'New task list',
              visualDensity: VisualDensity.compact,
              icon: const Icon(LucideIcons.plus, size: 20),
              color: colors.overlay1,
              onPressed: session.reachable
                  ? () => createTaskList(context, workspace.id)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskListTile extends StatelessWidget {
  const _TaskListTile(this.list);

  final TaskList list;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final open = list.open.length;
    return ListTile(
      visualDensity: const VisualDensity(vertical: -3),
      contentPadding: const EdgeInsets.only(left: 28, right: 4),
      leading: const Icon(LucideIcons.listTodo, size: 20),
      minLeadingWidth: 20,
      horizontalTitleGap: 14,
      title: Text(list.name, overflow: TextOverflow.ellipsis),
      trailing: SizedBox(
        width: 40,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surface0,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$open',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: open == 0 ? colors.overlay1 : colors.text,
              ),
            ),
          ),
        ),
      ),
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute<void>(builder: (_) => TaskListScreen.of(list))),
      onLongPress: () => showActions(
        context,
        title: list.name,
        actions: {
          'Rename': (
            icon: LucideIcons.pencil,
            run: () => renameTaskList(context, list),
          ),
          'Delete': (
            icon: LucideIcons.trash2,
            run: () => deleteTaskList(context, list),
          ),
        },
      ),
    );
  }
}

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({
    super.key,
    required this.workspaceId,
    required this.listId,
  });

  TaskListScreen.of(TaskList list, {super.key})
    : workspaceId = list.workspaceId,
      listId = list.id;

  final String workspaceId;
  final int listId;

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  final _newTask = TextEditingController();

  @override
  void dispose() {
    _newTask.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final list = session.taskList(widget.workspaceId, widget.listId);
    if (list == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This task list is deleted.')),
      );
    }
    final colors = Catppuccin.of(context);
    final workspace = session.workspace(list.workspaceId);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: session.reachable ? () => renameTaskList(context, list) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(list.name, overflow: TextOverflow.ellipsis),
              if (workspace != null)
                Text(
                  workspace.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: colors.subtext0,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          MoreMenu(
            actions: {
              'Rename': (
                icon: LucideIcons.pencil,
                run: () => renameTaskList(context, list),
              ),
              'Delete': (
                icon: LucideIcons.trash2,
                run: () async {
                  final navigator = Navigator.of(context);
                  if (await deleteTaskList(context, list)) navigator.pop();
                },
              ),
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: list.tasks.isEmpty
                ? Center(
                    child: Text(
                      'No task',
                      style: TextStyle(color: colors.subtext0),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      for (final task in list.open) _TaskTile(list, task),
                      if (list.done.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text('DONE', style: colors.sectionStyle),
                        ),
                      for (final task in list.done) _TaskTile(list, task),
                    ],
                  ),
          ),
          _composer(list),
        ],
      ),
    );
  }

  Widget _composer(TaskList list) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.mantle,
        border: Border(top: BorderSide(color: colors.surface0)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _newTask,
                  enabled: session.reachable,
                  minLines: 1,
                  maxLines: 5,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: composerDecoration(context, hint: 'New task'),
                  textInputAction: TextInputAction.send,
                  onEditingComplete: () => _add(list),
                ),
              ),
              const SizedBox(width: 8),
              ListenableBuilder(
                listenable: _newTask,
                builder: (context, _) => IconButton.filled(
                  tooltip: 'Add',
                  icon: const Icon(LucideIcons.plus),
                  onPressed:
                      session.reachable && _newTask.text.trim().isNotEmpty
                      ? () => _add(list)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _add(TaskList list) {
    final text = _newTask.text.trim();
    if (text.isEmpty) return;
    ZorgScope.of(context).addTask(list, text);
    _newTask.clear();
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile(this.list, this.task);

  final TaskList list;
  final Task task;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4, right: 16),
      visualDensity: const VisualDensity(vertical: -4),
      minLeadingWidth: 0,
      horizontalTitleGap: 4,
      leading: Checkbox(
        value: task.done,
        onChanged: session.reachable
            ? (done) => session.setTaskDone(list, task, done!)
            : null,
      ),
      title: Text(
        task.text,
        style: task.done
            ? TextStyle(
                fontWeight: FontWeight.w400,
                color: colors.overlay1,
                decoration: TextDecoration.lineThrough,
                decorationColor: colors.overlay1,
              )
            : const TextStyle(fontWeight: FontWeight.w400),
      ),
      subtitle: task.reference == null
          ? null
          : Text(
              task.reference!,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: monospace,
                fontSize: 12,
                color: colors.subtext0,
              ),
            ),
      onTap: session.reachable ? () => _edit(context) : null,
      onLongPress: () => showActions(
        context,
        title: task.text,
        actions: {
          'Edit': (icon: LucideIcons.pencil, run: () => _edit(context)),
          'Delete': (
            icon: LucideIcons.trash2,
            run: () => session.deleteTask(list, task),
          ),
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final session = ZorgScope.of(context);
    final text = await askName(
      context,
      title: 'Edit the task',
      action: 'Save',
      label: 'Task',
      initial: task.text,
    );
    if (text != null) session.editTask(list, task, text);
  }
}
