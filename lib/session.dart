import 'dart:async';

import 'package:flutter/widgets.dart';

import 'model.dart';

class ZorgSession extends ChangeNotifier {
  ZorgSession({
    required this._workspaces,
    required this._agents,
    required this._taskLists,
    this.replyDelay = const Duration(seconds: 2),
  });

  final List<Workspace> _workspaces;
  final List<Agent> _agents;
  final List<TaskList> _taskLists;
  final Duration replyDelay;
  final Map<String, Timer> _replies = {};
  int _nextId = 0;

  bool syncing = false;
  DateTime? unreachableSince;

  bool get reachable => unreachableSince == null;

  List<Workspace> get workspaces => List.unmodifiable(_workspaces);

  List<Agent> get agents => List.unmodifiable(_agents);

  Workspace? workspace(String id) =>
      _workspaces.where((workspace) => workspace.id == id).firstOrNull;

  Agent? agent(String id) =>
      _agents.where((agent) => agent.id == id).firstOrNull;

  List<Agent> agentsOf(String workspaceId) =>
      _agents.where((agent) => agent.workspaceId == workspaceId).toList();

  List<TaskList> taskListsOf(String workspaceId) =>
      _taskLists.where((list) => list.workspaceId == workspaceId).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  TaskList? taskList(String id) =>
      _taskLists.where((list) => list.id == id).firstOrNull;

  void startSync() => _change(() => syncing = true);

  void stopSync() => _change(() {
    syncing = false;
    unreachableSince = null;
  });

  void lostContact(DateTime since) => _change(() => unreachableSince = since);

  void regainedContact() => _change(() => unreachableSince = null);

  Workspace createWorkspace(String name) {
    final workspace = Workspace(id: _newId('workspace'), name: name);
    _change(() => _workspaces.add(workspace));
    return workspace;
  }

  void closeWorkspace(String id) => _change(() {
    for (final agent in agentsOf(id)) {
      _replies.remove(agent.id)?.cancel();
    }
    _agents.removeWhere((agent) => agent.workspaceId == id);
    _taskLists.removeWhere((list) => list.workspaceId == id);
    _workspaces.removeWhere((workspace) => workspace.id == id);
  });

  Agent startAgent(String workspaceId) {
    final taken = agentsOf(workspaceId).map((agent) => agent.name).toSet();
    var number = 1;
    while (taken.contains('Claude $number')) {
      number++;
    }
    final agent = Agent(
      id: _newId('agent'),
      workspaceId: workspaceId,
      name: 'Claude $number',
    );
    _change(() => _agents.add(agent));
    return agent;
  }

  void renameAgent(String id, String name) =>
      _update(id, (agent) => agent.name = name);

  void closeAgent(String id) => _change(() {
    _replies.remove(id)?.cancel();
    _agents.removeWhere((agent) => agent.id == id);
  });

  void markRead(String id) => _update(id, (agent) => agent.unread = false);

  void send(String id, String text) => _update(id, (agent) {
    agent.thread.add(UserMessage(text));
    _work(agent, _askPermission);
  });

  void stop(String id) => _update(id, (agent) {
    _replies.remove(id)?.cancel();
    agent.thread.add(Notice('Interrupted'));
    agent.state = AgentState.idle;
  });

  void compact(String id) => _update(id, (agent) {
    agent.thread.add(Notice('Conversation compacted'));
  });

  void clear(String id) => _update(id, (agent) {
    agent.thread.clear();
    agent.state = AgentState.idle;
  });

  void answerPermission(String id, PermissionRequest request, String option) =>
      _update(id, (agent) {
        request.answer = option;
        _work(agent, _finish);
      });

  void answerQuestion(String id, Question question, String option) =>
      _update(id, (agent) {
        question.answer = option;
        _work(agent, _finish);
      });

  TaskList createTaskList(String workspaceId, String name) {
    final list = TaskList(
      id: _newId('list'),
      workspaceId: workspaceId,
      name: name,
    );
    _change(() => _taskLists.add(list));
    return list;
  }

  void renameTaskList(String id, String name) =>
      _updateList(id, (list) => list.name = name);

  void deleteTaskList(String id) =>
      _change(() => _taskLists.removeWhere((list) => list.id == id));

  void addTask(String listId, String text) =>
      _updateList(listId, (list) => list.tasks.insert(0, Task(text)));

  void editTask(String listId, Task task, String text) =>
      _updateList(listId, (_) => task.text = text);

  void setTaskDone(String listId, Task task, bool done) =>
      _updateList(listId, (list) {
        list.tasks.remove(task);
        task.done = done;
        list.tasks.insert(list.open.length, task);
      });

  void deleteTask(String listId, Task task) =>
      _updateList(listId, (list) => list.tasks.remove(task));

  @override
  void dispose() {
    for (final reply in _replies.values) {
      reply.cancel();
    }
    super.dispose();
  }

  void _work(Agent agent, void Function(Agent agent) reply) {
    agent.state = AgentState.working;
    _replies.remove(agent.id)?.cancel();
    _replies[agent.id] = Timer(replyDelay, () {
      _replies.remove(agent.id);
      _change(() => reply(agent));
    });
  }

  void _askPermission(Agent agent) {
    agent.thread.add(
      PermissionRequest(
        'Run the tests?',
        detail: 'flutter test',
        options: ['Yes', 'No, and tell Claude what to do differently'],
      ),
    );
    agent.state = AgentState.waitingForPermission;
  }

  void _finish(Agent agent) {
    agent.thread.add(
      AgentMessage('Done. This is a demo reply from Zorg Remote.'),
    );
    agent.state = AgentState.idle;
    agent.unread = true;
  }

  String _newId(String kind) => '$kind-new-${_nextId++}';

  void _update(String id, void Function(Agent agent) change) {
    final agent = this.agent(id);
    if (agent != null) _change(() => change(agent));
  }

  void _updateList(String id, void Function(TaskList list) change) {
    final list = taskList(id);
    if (list != null) _change(() => change(list));
  }

  void _change(VoidCallback change) {
    change();
    notifyListeners();
  }
}

class ZorgScope extends InheritedNotifier<ZorgSession> {
  const ZorgScope({
    super.key,
    required ZorgSession session,
    required super.child,
  }) : super(notifier: session);

  static ZorgSession of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZorgScope>()!.notifier!;
}
