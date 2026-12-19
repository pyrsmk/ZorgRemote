import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'connection.dart';
import 'model.dart';
import 'protocol.dart';
import 'push.dart';

const _pingEvery = Duration(seconds: 15);
const _silentBeatsLimit = 2;
const _reconnectDelays = [1, 2, 5, 10, 30];
const _unreachable = 'Zorg is unreachable.';

class ZorgSession extends ChangeNotifier {
  ZorgSession({
    required this._connect,
    this.pairing,
    List<String> openWorkspaces = const [],
    this.agentCommand = defaultAgentCommand,
    this.storePairing = savePairing,
    this.storeOpenWorkspaces = saveOpenWorkspaces,
    this.storeAgentCommand = saveAgentCommand,
    PushTarget? push,
  }) : _openIds = [...openWorkspaces],
       _push = push {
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

  Pairing? pairing;
  String? refusal;
  bool connected = false;
  DateTime? unreachableSince;
  String agentCommand;

  List<String> _openIds;
  List<CatalogEntry> _catalog = [];
  List<Workspace> _workspaces = [];
  List<Agent> _agents = [];
  List<TaskList> _taskLists = [];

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
  final Set<String> _markingRead = {};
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

  Agent? agent(String id) =>
      _agents.where((agent) => agent.id == id).firstOrNull;

  List<Agent> agentsOf(String workspaceId) =>
      _agents.where((agent) => agent.workspaceId == workspaceId).toList();

  List<TaskList> taskListsOf(String workspaceId) =>
      _taskLists.where((list) => list.workspaceId == workspaceId).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  AgentThread? thread(String agentId) =>
      _thread?.agentId == agentId ? _thread : null;

  TaskList? taskList(String workspaceId, int id) => _taskLists
      .where((list) => list.workspaceId == workspaceId && list.id == id)
      .firstOrNull;

  void pair(Pairing pairing) {
    this.pairing = pairing;
    refusal = null;
    storePairing(pairing);
    _disconnect();
    _change(_clear);
    _open();
  }

  void unpair() {
    _disconnect();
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

  Future<String?> startAgent(String workspaceId) async {
    openWorkspace(workspaceId);
    final result = await _command('start_agent', {
      'workspace': workspaceId,
      'agent_command': agentCommand,
    });
    final agentId = result?['agent'] as String?;
    if (agentId == null) return null;
    await _until(() => agent(agentId) != null);
    return agentId;
  }

  void closeAgent(String id) => _command('close_agent', {'agent': id});

  Future<void> markRead(String id) async {
    if (!connected || !_markingRead.add(id)) return;
    await _command('mark_read', {'agent': id});
    _markingRead.remove(id);
  }

  List<OutgoingMessage> outgoing(String agentId) =>
      List.unmodifiable(_outboxes[agentId]?.messages ?? const []);

  Future<void> send(String id, String text) async {
    final outbox = _outboxes[id] ??= Outbox();
    late final OutgoingMessage message;
    _change(() => message = outbox.add(text, thread(id)));
    if (await _command('send', {'agent': id, 'text': text}) == null) {
      _change(() => outbox.drop(message));
    }
  }

  void stop(String id) => _command('stop', {'agent': id});

  void compact(String id) => _command('compact', {'agent': id});

  void clear(String id) => _command('clear', {'agent': id});

  void setEffort(String id, String level) =>
      _command('effort', {'agent': id, 'level': level});

  void setUltracode(String id, bool on) =>
      _command('ultracode', {'agent': id, 'on': on});

  Future<bool> answerPermission(
    String id,
    PermissionRequest request,
    int choice,
  ) async =>
      await _command('answer', {
        'agent': id,
        'request': ?request.id,
        'choice': choice,
      }) !=
      null;

  Future<bool> answerQuestion(
    String id,
    QuestionRequest request, {
    List<List<int>>? choices,
    String? text,
  }) async =>
      await _command('answer', {
        'agent': id,
        'request': ?request.id,
        'choices': ?choices,
        'text': ?text,
      }) !=
      null;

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

  Future<({String upload, String path})?> uploadChunk(
    String name,
    List<int> data, {
    String? upload,
  }) async {
    final result = await _command('upload_file', {
      'name': name,
      'data': base64Encode(data),
      'upload': ?upload,
    });
    if (result == null) return null;
    return (upload: result['upload'] as String, path: result['path'] as String);
  }

  Future<TaskList?> createTaskList(String workspaceId, String name) async {
    final result = await _command('create_task_list', {
      'workspace': workspaceId,
      'name': name,
    });
    final listId = result?['list'] as int?;
    if (listId == null) return null;
    await _until(() => taskList(workspaceId, listId) != null);
    return taskList(workspaceId, listId);
  }

  void renameTaskList(TaskList list, String name) =>
      _command('rename_task_list', {..._listOf(list), 'name': name});

  void deleteTaskList(TaskList list) =>
      _command('delete_task_list', _listOf(list));

  void addTask(TaskList list, String text) =>
      _command('add_task', {..._listOf(list), 'text': text});

  void editTask(TaskList list, Task task, String text) =>
      _command('edit_task', {..._listOf(list), 'task': task.id, 'text': text});

  void setTaskDone(TaskList list, Task task, bool done) => _command(
    'set_task_done',
    {..._listOf(list), 'task': task.id, 'done': done},
  );

  void deleteTask(TaskList list, Task task) =>
      _command('delete_task', {..._listOf(list), 'task': task.id});

  @override
  void dispose() {
    _pushChanges?.cancel();
    _disconnect();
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
        });
        if (reconnected) _registered();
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
    pairing = null;
    storePairing(null);
    _change(() {
      refusal = reason;
      _clear();
    });
  }

  void _disconnect() {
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
      pending.complete({'type': 'result', 'error': _unreachable});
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
    _agents = [];
    _taskLists = [];
    _thread = null;
    _usage = null;
    _outboxes.clear();
  }

  void _apply(ZorgState state) {
    _catalog = state.catalog;
    _workspaces = state.workspaces;
    _agents = state.agents;
    _taskLists = state.taskLists;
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

  Future<Frame?> _command(String name, Map<String, Object?> arguments) async {
    final connection = _connection;
    if (connection == null || !connected) {
      _errors.add(_unreachable);
      return null;
    }
    final id = _nextCommand++;
    final answer = Completer<Frame>();
    _pending[id] = answer;
    connection.send(commandFrame(id, name, arguments));
    final result = await answer.future;
    if (result['error'] case final String error) {
      if (!_errors.isClosed) _errors.add(error);
      return null;
    }
    return result;
  }

  Future<void> _until(bool Function() condition) async {
    if (condition()) return;
    final reached = Completer<void>();
    void check() {
      if (condition() && !reached.isCompleted) reached.complete();
    }

    addListener(check);
    try {
      await reached.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      return;
    } finally {
      removeListener(check);
    }
  }

  Map<String, Object?> _listOf(TaskList list) => {
    'workspace': list.workspaceId,
    'list': list.id,
  };

  void _registered() {
    if (_watchers.isNotEmpty) _watchLast();
    if (_push?.current case final target?) _registerPush(target);
  }

  void _registerPush(String token) {
    if (connected) _command('register_push', {'token': token});
  }

  void _watchLast() {
    final agentId = _watchers.lastOrNull;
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
