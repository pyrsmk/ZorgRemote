import 'dart:convert';

import 'model.dart';

const protocolVersion = 1;

class Pairing {
  const Pairing({required this.host, required this.port, required this.token});

  final String host;
  final int port;
  final String token;

  static Pairing? fromQrCode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    return Pairing.fromJson(json);
  }

  static Pairing? fromJson(Object? json) => switch (json) {
    {'host': String host, 'port': int port, 'token': String token} => Pairing(
      host: host,
      port: port,
      token: token,
    ),
    _ => null,
  };

  Map<String, Object> toJson() => {'host': host, 'port': port, 'token': token};

  Uri get uri => Uri(scheme: 'ws', host: host, port: port, path: '/');
}

typedef Frame = Map<String, Object?>;

Frame helloFrame(String token) => {
  'type': 'hello',
  'token': token,
  'version': protocolVersion,
};

const Frame pingFrame = {'type': 'ping'};

const Frame pongFrame = {'type': 'pong'};

Frame commandFrame(int id, String command, Map<String, Object?> arguments) => {
  'type': 'command',
  'id': id,
  'command': command,
  ...arguments,
};

class ZorgState {
  ZorgState({
    required this.workspaces,
    required this.agents,
    required this.taskLists,
  });

  factory ZorgState.fromFrame(Frame frame) => ZorgState(
    workspaces: [
      for (final workspace in frame['workspaces'] as List)
        _workspace(workspace as Map),
    ],
    agents: [for (final agent in frame['agents'] as List) _agent(agent as Map)],
    taskLists: [
      for (final list in frame['task_lists'] as List) _taskList(list as Map),
    ],
  );

  final List<Workspace> workspaces;
  final List<Agent> agents;
  final List<TaskList> taskLists;

  static Workspace _workspace(Map json) => Workspace(
    id: json['id'] as String,
    name: json['name'] as String,
    projects: [
      for (final project in json['projects'] as List)
        Project(
          name: (project as Map)['name'] as String,
          folder: project['folder'] as String,
          branch: project['branch'] as String?,
        ),
    ],
  );

  static Agent _agent(Map json) => Agent(
    id: json['id'] as String,
    workspaceId: json['workspace'] as String,
    name: json['name'] as String,
    state: switch (json['state']) {
      'working' => AgentState.working,
      'waiting_for_permission' => AgentState.waitingForPermission,
      _ => AgentState.idle,
    },
    unread: json['unread'] as bool,
  );

  static TaskList _taskList(Map json) => TaskList(
    id: json['id'] as int,
    workspaceId: json['workspace'] as String,
    name: json['name'] as String,
    tasks: [
      for (final task in json['tasks'] as List)
        Task(
          (task as Map)['text'] as String,
          id: task['id'] as int,
          done: task['done'] as bool,
          reference: task['reference'] as String?,
        ),
    ],
  );
}
