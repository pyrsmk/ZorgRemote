import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'calls.dart';
import 'connection.dart';
import 'files.dart';
import 'model.dart';
import 'protocol.dart';
import 'push.dart';

const _pingEvery = Duration(seconds: 15);
const _silentBeatsLimit = 2;
const _reconnectDelays = [1, 2, 5, 10, 30];
const _unreachable = 'Zorg is unreachable.';
const localAgentPrefix = 'local:';

abstract interface class Uploader {
  Future<CallReply> upload(LocalFile file, {required String call});

  Future<void> discard(LocalFile file);
}

class ZorgSession extends ChangeNotifier {
  ZorgSession({
    required this._connect,
    this.pairing,
    List<String> openWorkspaces = const [],
    this.agentCommand = defaultAgentCommand,
    this.storePairing = savePairing,
    this.storeOpenWorkspaces = saveOpenWorkspaces,
    this.storeAgentCommand = saveAgentCommand,
    QueuedCalls queued = const QueuedCalls(),
    Future<void> Function(QueuedCalls queued) storeCalls = saveCalls,
    PushTarget? push,
  }) : _openIds = [...openWorkspaces],
       _push = push {
    calls = CallQueue(
      run: _run,
      onAnswered: _answered,
      onRefused: _refusedCall,
      store: storeCalls,
      restored: queued,
    )..addListener(_queueChanged);
    for (final call in calls.calls.where((call) => call.command == 'send')) {
      _outboxOf(call.arguments['agent'] as String)
          .add(_shownText(call), null, call: call.id);
    }
    _rebuild();
    _pushChanges = push?.changes.listen(_registerPush);
    _open();
  }

  final Connect _connect;
  final Future<void> Function(Pairing? pairing) storePairing;
  final Future<void> Function(List<String> ids) storeOpenWorkspaces;
  final Future<void> Function(String command) storeAgentCommand;
  final _errors = StreamController<String>.broadcast();
  final PushTarget? _push;
  StreamSubscription<String>? _pushChanges;
  late final CallQueue calls;
  Uploader? uploader;

  Pairing? pairing;
  String? refusal;
  bool connected = false;
  DateTime? unreachableSince;
  String agentCommand;

  List<String> _openIds;
  List<CatalogEntry> _catalog = [];
  List<Workspace> _workspaces = [];
  List<Agent> _zorgAgents = [];
  List<TaskList> _zorgTaskLists = [];
  List<Agent> _agents = [];
  List<TaskList> _taskLists = [];
  final Map<String, String> _agentAliases = {};
  final Map<int, int> _localIds = {};

  ZorgConnection? _connection;
  StreamSubscription<Frame>? _frames;
  Timer? _heartbeat;
  Timer? _reconnect;
  int _silentBeats = 0;
  int _attempt = 0;
  int _failures = 0;
  int _nextCommand = 0;
  final Map<int, Completer<Frame>> _pending = {};
  final Map<int, _Download> _downloads = {};
  final List<String> _watchers = [];
  AgentThread? _thread;
  PlanUsage? _usage;
  final Map<String, Outbox> _outboxes = {};

  bool get paired => pairing != null;

  bool get reachable => connected;

  Stream<String> get errors => _errors.stream;

  List<Workspace> get workspaces => List.unmodifiable(_workspaces);

  List<String> get openWorkspaces => List.unmodifiable(_openIds);

  List<CatalogEntry> get catalog => List.unmodifiable(_catalog);

  List<Agent> get agents => List.unmodifiable(_agents);

  PlanUsage? get usage => _usage;

  Workspace? workspace(String id) =>
      _workspaces.where((workspace) => workspace.id == id).firstOrNull;

  Agent? agent(String id) {
    final agentId = _agentIdOf(id);
    return _agents.where((agent) => agent.id == agentId).firstOrNull;
  }

  List<Agent> agentsOf(String workspaceId) =>
      _agents.where((agent) => agent.workspaceId == workspaceId).toList();

  List<TaskList> taskListsOf(String workspaceId) =>
      _taskLists.where((list) => list.workspaceId == workspaceId).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  AgentThread? thread(String agentId) =>
      _thread?.agentId == _agentIdOf(agentId) ? _thread : null;

  TaskList? taskList(String workspaceId, int id) {
    final listId = _taskIdOf(id);
    return _taskLists
        .where((list) => list.workspaceId == workspaceId && list.id == listId)
        .firstOrNull;
  }

  void pair(Pairing pairing) {
    this.pairing = pairing;
    refusal = null;
    storePairing(pairing);
    _disconnect();
    calls.clear();
    _change(_clear);
    _open();
  }

  void unpair() {
    _disconnect();
    calls.clear();
    pairing = null;
    storePairing(null);
    _change(_clear);
  }

  void openWorkspace(String id) {
    if (_openIds.contains(id)) return;
    _setOpen([..._openIds, id]);
  }

  void closeWorkspace(String id) =>
      _setOpen(_openIds.where((open) => open != id).toList());

  void setAgentCommand(String command) {
    _change(() => agentCommand = command);
    storeAgentCommand(command);
  }

  String startAgent(String workspaceId) {
    openWorkspace(workspaceId);
    final agentId = '$localAgentPrefix${calls.takeLocalId()}';
    calls.add(
      'start_agent',
      {'workspace': workspaceId, 'agent_command': agentCommand},
      local: {'agent': agentId},
    );
    return agentId;
  }

  void closeAgent(String id) =>
      calls.add('close_agent', {'agent': _agentIdOf(id)});

  void markRead(String id) {
    if (agent(id)?.unread != true) return;
    calls.add('mark_read', {'agent': _agentIdOf(id)});
  }

  List<OutgoingMessage> outgoing(String agentId) =>
      List.unmodifiable(_outboxes[_agentIdOf(agentId)]?.messages ?? const []);

  void send(String id, String text, {List<LocalFile> files = const []}) {
    final agentId = _agentIdOf(id);
    final call = calls.add('send', {
      'agent': agentId,
      'text': text.trim(),
    }, files: files);
    _change(
      () =>
          _outboxOf(agentId)
              .add(_shownText(call), thread(agentId), call: call.id),
    );
  }

  void stop(String id) => calls.add('stop', {'agent': _agentIdOf(id)});

  void compact(String id) => calls.add('compact', {'agent': _agentIdOf(id)});

  void clear(String id) => calls.add('clear', {'agent': _agentIdOf(id)});

  void setEffort(String id, String level) =>
      calls.add('effort', {'agent': _agentIdOf(id), 'level': level});

  void setUltracode(String id, bool on) =>
      calls.add('ultracode', {'agent': _agentIdOf(id), 'on': on});

  void answerPermission(String id, PermissionRequest request, int choice) =>
      calls.add(
        'answer',
        {'agent': _agentIdOf(id), 'request': ?request.id, 'choice': choice},
        local: {'request': request.key},
      );

  void answerQuestion(
    String id,
    QuestionRequest request, {
    List<List<int>>? choices,
    String? text,
  }) => calls.add(
    'answer',
    {
      'agent': _agentIdOf(id),
      'request': ?request.id,
      'choices': ?choices,
      'text': ?text,
    },
    local: {'request': request.key},
  );

  void watch(String agentId) {
    _watchers.add(agentId);
    _watchLast();
  }

  void unwatch(String agentId) {
    final index = _watchers.lastIndexOf(agentId);
    if (index < 0) return;
    _watchers.removeAt(index);
    _watchLast();
  }

  Future<void> fetchFile(
    String path, {
    required void Function(List<int> data) onData,
    void Function(int received, int size)? onProgress,
  }) async {
    final connection = _connection;
    if (connection == null || !connected) {
      throw const FileFetchError(_unreachable);
    }
    final id = _nextCommand++;
    final download = _downloads[id] = _Download(onData, onProgress);
    final answer = Completer<Frame>();
    _pending[id] = answer;
    connection.send(commandFrame(id, 'fetch_file', {'path': path}));
    final result = await answer.future;
    if (result['error'] case final String error) {
      _downloads.remove(id);
      throw FileFetchError(error);
    }
    if (download.size == 0) {
      _downloads.remove(id);
      download.done.complete();
    }
    return download.done.future;
  }

  Future<CallReply> uploadChunk(
    String name,
    List<int> data, {
    String? upload,
    required String call,
  }) => _call('upload_file', {
    'name': name,
    'data': base64Encode(data),
    'upload': ?upload,
  }, call);

  TaskList createTaskList(String workspaceId, String name) {
    final listId = calls.takeLocalId();
    calls.add(
      'create_task_list',
      {'workspace': workspaceId, 'name': name},
      local: {'list': listId},
    );
    return taskList(workspaceId, listId)!;
  }

  void renameTaskList(TaskList list, String name) =>
      calls.add('rename_task_list', {..._listOf(list), 'name': name});

  void deleteTaskList(TaskList list) =>
      calls.add('delete_task_list', _listOf(list));

  void addTask(TaskList list, String text) => calls.add(
    'add_task',
    {..._listOf(list), 'text': text},
    local: {'task': calls.takeLocalId()},
  );

  void editTask(TaskList list, Task task, String text) => calls.add(
    'edit_task',
    {..._listOf(list), 'task': _taskIdOf(task.id), 'text': text},
  );

  void setTaskDone(TaskList list, Task task, bool done) => calls.add(
    'set_task_done',
    {..._listOf(list), 'task': _taskIdOf(task.id), 'done': done},
  );

  void deleteTask(TaskList list, Task task) =>
      calls.add('delete_task', {..._listOf(list), 'task': _taskIdOf(task.id)});

  @override
  void dispose() {
    _pushChanges?.cancel();
    _disconnect();
    calls.dispose();
    _errors.close();
    super.dispose();
  }

  Future<void> _open() async {
    final pairing = this.pairing;
    if (pairing == null) return;
    final attempt = ++_attempt;
    final ZorgConnection connection;
    try {
      connection = await _connect(pairing);
    } on Object {
      if (attempt == _attempt) _lose();
      return;
    }
    if (attempt != _attempt || !paired) {
      connection.close();
      return;
    }
    _connection = connection;
    _silentBeats = 0;
    _frames = connection.frames.listen(
      _receive,
      onDone: () => _closed(connection),
      onError: (Object _) => _closed(connection),
    );
    _heartbeat = Timer.periodic(_pingEvery, (_) => _beat(connection));
    connection.send(helloFrame(pairing.token, _openIds));
  }

  void _receive(Frame frame) {
    _silentBeats = 0;
    switch (frame['type']) {
      case 'state':
        final reconnected = !connected;
        _change(() {
          _apply(ZorgState.fromFrame(frame));
          connected = true;
          unreachableSince = null;
          _failures = 0;
          calls.settle(_confirmed);
          _rebuild();
        });
        if (reconnected) _registered();
        calls.online = true;
      case 'thread':
        _receiveThread(frame);
      case 'file_chunk':
        _receiveChunk(frame);
      case 'refused':
        _refused(frame['reason'] as String? ?? 'Zorg refused this phone.');
      case 'ping':
        _connection?.send(pongFrame);
      case 'result':
        _downloads[frame['id']]?.size = frame['size'] as int? ?? 0;
        _pending.remove(frame['id'])?.complete(frame);
    }
  }

  void _beat(ZorgConnection connection) {
    if (++_silentBeats >= _silentBeatsLimit) {
      _closed(connection);
    } else {
      connection.send(pingFrame);
    }
  }

  void _closed(ZorgConnection connection) {
    if (connection != _connection) return;
    _lose();
  }

  void _lose() {
    _disconnect();
    if (!paired) return;
    _change(() {
      connected = false;
      unreachableSince ??= DateTime.now();
    });
    final delay =
        _reconnectDelays[_failures.clamp(0, _reconnectDelays.length - 1)];
    _failures++;
    _reconnect = Timer(Duration(seconds: delay), _open);
  }

  void _refused(String reason) {
    _disconnect();
    calls.clear();
    pairing = null;
    storePairing(null);
    _change(() {
      refusal = reason;
      _clear();
    });
  }

  void _disconnect() {
    calls.online = false;
    _attempt++;
    _reconnect?.cancel();
    _reconnect = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _frames?.cancel();
    _frames = null;
    _connection?.close();
    _connection = null;
    connected = false;
    for (final pending in _pending.values) {
      pending.complete({'type': 'result', 'error': _unreachable, 'lost': true});
    }
    _pending.clear();
    for (final download in _downloads.values) {
      download.done.completeError(const FileFetchError(_unreachable));
    }
    _downloads.clear();
  }

  void _clear() {
    connected = false;
    unreachableSince = null;
    _failures = 0;
    _catalog = [];
    _workspaces = [];
    _zorgAgents = [];
    _zorgTaskLists = [];
    _agents = [];
    _taskLists = [];
    _agentAliases.clear();
    _localIds.clear();
    _thread = null;
    _usage = null;
    _outboxes.clear();
  }

  void _apply(ZorgState state) {
    _catalog = state.catalog;
    _workspaces = state.workspaces;
    _zorgAgents = state.agents;
    _zorgTaskLists = state.taskLists;
    _usage = state.usage;
    final existing = {for (final entry in _catalog) entry.id};
    if (_openIds.every(existing.contains)) return;
    _openIds = _openIds.where(existing.contains).toList();
    storeOpenWorkspaces(_openIds);
  }

  void _setOpen(List<String> ids) {
    _change(() => _openIds = ids);
    storeOpenWorkspaces(ids);
    if (connected) _command('set_open', {'workspaces': ids});
  }

  Future<void> _command(String name, Map<String, Object?> arguments) async {
    final connection = _connection;
    if (connection == null || !connected) return;
    final id = _nextCommand++;
    final answer = Completer<Frame>();
    _pending[id] = answer;
    connection.send(commandFrame(id, name, arguments));
    final result = await answer.future;
    if (result['lost'] == true) return;
    if (result['error'] case final String error) {
      if (!_errors.isClosed) _errors.add(error);
    }
  }

  Future<CallReply> _call(
    String name,
    Map<String, Object?> arguments,
    String call,
  ) async {
    final connection = _connection;
    if (connection == null || !connected) return const Lost();
    final id = _nextCommand++;
    final answer = Completer<Frame>();
    _pending[id] = answer;
    connection.send({...commandFrame(id, name, arguments), 'call': call});
    final result = await answer.future;
    if (result['lost'] == true) return const Lost();
    if (result['error'] case final String error) return Refused(error);
    return Answered(result);
  }

  Future<CallReply> _run(Call call) async {
    for (var index = call.uploaded.length; index < call.files.length; index++) {
      final reply = await uploader!.upload(
        call.files[index],
        call: '${call.id}/$index',
      );
      if (reply is! Answered) return reply;
      call.uploaded.add(reply.result['path'] as String);
      calls.save();
    }
    final arguments = call.command == 'send'
        ? {...call.arguments, 'text': _sentText(call)}
        : call.arguments;
    return _call(call.command, arguments, call.id);
  }

  void _answered(Call call) {
    final result = call.result!;
    switch (call.command) {
      case 'start_agent':
        final local = call.local['agent'] as String;
        final agentId = result['agent'] as String;
        _agentAliases[local] = agentId;
        for (final later in calls.calls) {
          if (later.arguments['agent'] == local) {
            later.arguments['agent'] = agentId;
          }
        }
        if (_outboxes.remove(local) case final outbox?) {
          _outboxes[agentId] = outbox;
        }
        if (_watchers.contains(local)) _watchLast();
      case 'create_task_list':
        _replaceLocalId(
          'list',
          call.local['list'] as int,
          result['list'] as int,
        );
      case 'add_task':
        _replaceLocalId(
          'task',
          call.local['task'] as int,
          result['task'] as int,
        );
      case 'send':
        _outboxes[call.arguments['agent']]?.messages
            .where((message) => message.call == call.id)
            .firstOrNull
            ?.text = _sentText(
          call,
        );
        _discardFiles(call);
    }
  }

  void _replaceLocalId(String field, int local, int id) {
    _localIds[local] = id;
    for (final later in calls.calls) {
      if (later.arguments[field] == local) later.arguments[field] = id;
    }
  }

  void _refusedCall(Call call, String error) {
    if (call.command == 'send') {
      final outbox = _outboxes[call.arguments['agent']];
      final message = outbox?.messages
          .where((message) => message.call == call.id)
          .firstOrNull;
      if (message != null) outbox!.drop(message);
      _discardFiles(call);
    }
    if (!_errors.isClosed) _errors.add(error);
  }

  void _discardFiles(Call call) {
    for (final file in call.files) {
      uploader?.discard(file);
    }
  }

  void _queueChanged() => _change(_rebuild);

  String _agentIdOf(String id) => _agentAliases[id] ?? id;

  int _taskIdOf(int id) => _localIds[id] ?? id;

  Outbox _outboxOf(String agentId) => _outboxes[agentId] ??= Outbox();

  String _shownText(Call call) => [
    if ((call.arguments['text'] as String).isNotEmpty) call.arguments['text'],
    for (final file in call.files) file.name,
  ].join('\n');

  String _sentText(Call call) => [
    if ((call.arguments['text'] as String).isNotEmpty) call.arguments['text'],
    if (call.uploaded.isNotEmpty) call.uploaded.join('\n'),
  ].join('\n\n');

  void _rebuild() {
    final agents = [..._zorgAgents];
    final lists = [for (final list in _zorgTaskLists) list.copyWith()];
    final pending = <String>{};
    Agent? agentOf(Object? id) =>
        agents.where((agent) => agent.id == id).firstOrNull;
    void changeAgent(Object? id, Agent Function(Agent agent) change) {
      final index = agents.indexWhere((agent) => agent.id == id);
      if (index >= 0) agents[index] = change(agents[index]);
    }

    int listIndex(Call call) => lists.indexWhere(
      (list) =>
          list.workspaceId == call.arguments['workspace'] &&
          list.id == call.arguments['list'],
    );
    void changeTasks(Call call, List<Task> Function(List<Task> tasks) change) {
      final index = listIndex(call);
      if (index >= 0) {
        lists[index] = lists[index].copyWith(tasks: change(lists[index].tasks));
      }
    }

    List<Task> changeTask(
      List<Task> tasks,
      Call call,
      Task Function(Task) change,
    ) => [
      for (final task in tasks)
        task.id == call.arguments['task'] ? change(task) : task,
    ];

    for (final call in calls.calls) {
      final arguments = call.arguments;
      if (!call.answered) {
        pending.add(
          (call.local['agent'] ?? arguments['agent'] ?? '') as String,
        );
      }
      switch (call.command) {
        case 'start_agent':
          final agentId = call.result?['agent'] ?? call.local['agent'];
          if (agentOf(agentId) == null) {
            final workspaceId = arguments['workspace'] as String;
            agents.add(
              Agent(
                id: agentId as String,
                workspaceId: workspaceId,
                name: 'Claude',
                label: workspaceName(workspaceId),
              ),
            );
          }
        case 'close_agent':
          agents.removeWhere((agent) => agent.id == arguments['agent']);
        case 'mark_read':
          changeAgent(
            arguments['agent'],
            (agent) => agent.copyWith(unread: false),
          );
        case 'effort':
          changeAgent(
            arguments['agent'],
            (agent) => agent.copyWith(effort: arguments['level'] as String),
          );
        case 'ultracode':
          changeAgent(
            arguments['agent'],
            (agent) => agent.copyWith(ultracode: arguments['on'] as bool),
          );
        case 'answer':
          changeAgent(
            arguments['agent'],
            (agent) => agent.request?.key == call.local['request']
                ? agent.copyWith(
                    withoutRequest: true,
                    state: AgentState.working,
                  )
                : agent,
          );
        case 'create_task_list':
          final listId = call.result?['list'] ?? call.local['list'];
          if (listIndex(call) < 0 &&
              !lists.any(
                (list) =>
                    list.workspaceId == arguments['workspace'] &&
                    list.id == listId,
              )) {
            lists.add(
              TaskList(
                id: listId as int,
                workspaceId: arguments['workspace'] as String,
                name: arguments['name'] as String,
              ),
            );
          }
        case 'rename_task_list':
          final index = listIndex(call);
          if (index >= 0) {
            lists[index] = lists[index].copyWith(
              name: arguments['name'] as String,
            );
          }
        case 'delete_task_list':
          final index = listIndex(call);
          if (index >= 0) lists.removeAt(index);
        case 'add_task':
          final taskId = call.result?['task'] ?? call.local['task'];
          changeTasks(
            call,
            (tasks) => tasks.any((task) => task.id == taskId)
                ? tasks
                : [
                    Task(arguments['text'] as String, id: taskId as int),
                    ...tasks,
                  ],
          );
        case 'edit_task':
          changeTasks(
            call,
            (tasks) => changeTask(
              tasks,
              call,
              (task) => task.copyWith(text: arguments['text'] as String),
            ),
          );
        case 'set_task_done':
          changeTasks(
            call,
            (tasks) => changeTask(
              tasks,
              call,
              (task) => task.copyWith(done: arguments['done'] as bool),
            ),
          );
        case 'delete_task':
          changeTasks(
            call,
            (tasks) =>
                tasks.where((task) => task.id != arguments['task']).toList(),
          );
      }
    }
    _agents = [
      for (final agent in agents)
        pending.contains(agent.id) ? agent.copyWith(pending: true) : agent,
    ];
    _taskLists = lists;
  }

  bool _confirmed(Call call) {
    final arguments = call.arguments;
    final agent = _zorgAgents
        .where((agent) => agent.id == arguments['agent'])
        .firstOrNull;
    final list = _zorgTaskLists
        .where(
          (list) =>
              list.workspaceId == arguments['workspace'] &&
              list.id == (call.result?['list'] ?? arguments['list']),
        )
        .firstOrNull;
    final task = list?.tasks
        .where((task) => task.id == (call.result?['task'] ?? arguments['task']))
        .firstOrNull;
    return switch (call.command) {
      'start_agent' => _zorgAgents.any(
        (agent) => agent.id == call.result!['agent'],
      ),
      'close_agent' => agent == null,
      'mark_read' => agent == null || !agent.unread,
      'effort' => agent == null || agent.effort == arguments['level'],
      'ultracode' => agent == null || agent.ultracode == arguments['on'],
      'answer' => agent?.request?.key != call.local['request'],
      'create_task_list' => list != null,
      'rename_task_list' => list == null || list.name == arguments['name'],
      'delete_task_list' => list == null,
      'add_task' => list == null || task != null,
      'edit_task' => task == null || task.text == arguments['text'],
      'set_task_done' => task == null || task.done == arguments['done'],
      'delete_task' => task == null,
      _ => true,
    };
  }

  String workspaceName(String workspaceId) =>
      workspace(workspaceId)?.name ??
      _catalog.where((entry) => entry.id == workspaceId).firstOrNull?.name ??
      workspaceId;

  Map<String, Object?> _listOf(TaskList list) => {
    'workspace': list.workspaceId,
    'list': _taskIdOf(list.id),
  };

  void _registered() {
    if (_watchers.isNotEmpty) _watchLast();
    if (_push?.current case final target?) _registerPush(target);
  }

  void _registerPush(String token) {
    if (connected) _command('register_push', {'token': token});
  }

  void _watchLast() {
    final watched = _watchers.lastOrNull;
    final agentId =
        watched == null || _agentIdOf(watched).startsWith(localAgentPrefix)
        ? null
        : _agentIdOf(watched);
    if (_thread?.agentId != agentId) {
      _thread = agentId == null ? null : AgentThread(agentId);
    }
    if (connected) _command('watch_agent', {'agent': agentId});
  }

  void _receiveThread(Frame frame) {
    final thread = _thread;
    if (thread == null || frame['agent'] != thread.agentId) return;
    final entries = [
      for (final entry in (frame['entries'] as List).cast<Map>())
        threadEntry(entry),
    ];
    _change(() {
      if (frame['reset'] == true) {
        thread.entries
          ..clear()
          ..addAll(entries);
        thread.truncated = frame['truncated'] == true;
      } else {
        for (final entry in entries) {
          final index = thread.entries.indexWhere((e) => e.id == entry.id);
          if (index < 0) {
            thread.entries.add(entry);
          } else {
            thread.entries[index] = entry;
          }
        }
      }
      thread.received = true;
      _outboxes[thread.agentId]?.settle(thread.entries);
    });
  }

  void _receiveChunk(Frame frame) {
    final id = frame['request'];
    final download = _downloads[id];
    if (download == null) return;
    final data = base64Decode(frame['data'] as String? ?? '');
    download.received += data.length;
    download.onData(data);
    download.onProgress?.call(download.received, download.size);
    if (frame['last'] == true) {
      _downloads.remove(id);
      download.done.complete();
    }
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

  static ZorgSession read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ZorgScope>()!.notifier!;
}

class FileFetchError implements Exception {
  const FileFetchError(this.message);

  final String message;

  @override
  String toString() => message;
}

class _Download {
  _Download(this.onData, this.onProgress) {
    done.future.ignore();
  }

  final void Function(List<int> data) onData;
  final void Function(int received, int size)? onProgress;
  final done = Completer<void>();
  int size = 0;
  int received = 0;
}
