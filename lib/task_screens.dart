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
      appBar: AppBar(title: const Text('Todos')),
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
                      for (final workspace in session.workspaces) ...[
                        _WorkspaceHeader(workspace),
                        for (final list in session.taskListsOf(workspace.id))
                          _TaskListTile(list),
                        if (session.taskListsOf(workspace.id).isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: Text(
                              'No task list',
                              style: TextStyle(color: colors.subtext0),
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
    return Padding(
      padding: const EdgeInsets.only(left: 16, top: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              workspace.name,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: Catppuccin.of(context).blue),
            ),
          ),
          IconButton(
            tooltip: 'New task list',
            icon: const Icon(Icons.add),
            onPressed: session.reachable
                ? () => createTaskList(context, workspace.id)
                : null,
          ),
          MoreMenu(
            actions: {'Close': () => session.closeWorkspace(workspace.id)},
          ),
        ],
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
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      title: Text(list.name, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${list.open.length} open · ${list.done.length} done',
        style: TextStyle(color: colors.subtext0),
      ),
      trailing: MoreMenu(
        actions: {
          'Rename': () => renameTaskList(context, list),
          'Delete': () => deleteTaskList(context, list),
        },
      ),
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute<void>(builder: (_) => TaskListScreen.of(list))),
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
                  style: TextStyle(fontSize: 12, color: colors.subtext0),
                ),
            ],
          ),
        ),
        actions: [
          MoreMenu(
            actions: {
              'Rename': () => renameTaskList(context, list),
              'Delete': () async {
                final navigator = Navigator.of(context);
                if (await deleteTaskList(context, list)) navigator.pop();
              },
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
                    children: [
                      for (final task in list.open) _TaskTile(list, task),
                      if (list.done.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text(
                            'Done',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.subtext0,
                            ),
                          ),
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
    return Material(
      color: Catppuccin.of(context).mantle,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newTask,
                  enabled: session.reachable,
                  minLines: 1,
                  maxLines: 5,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'New task',
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _add(list),
                ),
              ),
              ListenableBuilder(
                listenable: _newTask,
                builder: (context, _) => IconButton.filled(
                  tooltip: 'Add',
                  icon: const Icon(Icons.add),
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
      contentPadding: const EdgeInsets.only(left: 4, right: 4),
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
                color: colors.subtext0,
                decoration: TextDecoration.lineThrough,
              )
            : null,
      ),
      subtitle: task.reference == null
          ? null
          : Text(
              task.reference!,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: colors.subtext0,
              ),
            ),
      trailing: MoreMenu(
        actions: {
          'Edit': () => _edit(context),
          'Delete': () => session.deleteTask(list, task),
        },
      ),
      onTap: session.reachable ? () => _edit(context) : null,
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
