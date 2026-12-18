import 'dart:convert';

import 'model.dart';

const protocolVersion = 5;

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

Frame helloFrame(String token, List<String> open) => {
  'type': 'hello',
  'token': token,
  'version': protocolVersion,
  'open': open,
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
    required this.catalog,
    required this.workspaces,
    required this.agents,
    required this.taskLists,
  });

  factory ZorgState.fromFrame(Frame frame) {
    final workspaces = [
      for (final workspace in frame['workspaces'] as List) workspace as Map,
    ];
    return ZorgState(
      catalog: [
        for (final entry in frame['catalog'] as List)
          _catalogEntry(entry as Map),
      ],
      workspaces: [for (final workspace in workspaces) _workspace(workspace)],
      agents: [
        for (final workspace in workspaces)
          for (final agent in workspace['agents'] as List)
            _agent(agent as Map, workspace['id'] as String),
      ],
      taskLists: [
        for (final workspace in workspaces)
          for (final list in workspace['task_lists'] as List)
            _taskList(list as Map, workspace['id'] as String),
      ],
    );
  }

  final List<CatalogEntry> catalog;
  final List<Workspace> workspaces;
  final List<Agent> agents;
  final List<TaskList> taskLists;

  static CatalogEntry _catalogEntry(Map json) => CatalogEntry(
    id: json['id'] as String,
    name: json['name'] as String,
    folders: [for (final folder in json['folders'] as List) folder as String],
  );

  static Workspace _workspace(Map json) => Workspace(
    id: json['id'] as String,
    name: json['name'] as String,
    running: json['running'] as bool,
    projects: [
      for (final project in json['projects'] as List)
        Project(
          name: (project as Map)['name'] as String,
          folder: project['folder'] as String,
          branch: project['branch'] as String?,
        ),
    ],
  );

  static Agent _agent(Map json, String workspaceId) {
    final request = _request(json['request']);
    return Agent(
      id: json['id'] as String,
      workspaceId: workspaceId,
      name: json['name'] as String,
      state: switch (json['state']) {
        'asleep' => AgentState.asleep,
        'working' => AgentState.working,
        'waiting_for_answer' => AgentState.waitingForAnswer,
        'waiting_for_permission' when request is QuestionRequest =>
          AgentState.waitingForAnswer,
        'waiting_for_permission' => AgentState.waitingForPermission,
        _ => AgentState.idle,
      },
      unread: json['unread'] as bool,
      error: json['error'] as String?,
      request: request,
      last: switch (json['last']) {
        final String line => plainText(line),
        _ => null,
      },
    );
  }

  static AgentRequest? _request(Object? json) {
    if (json is! Map) return null;
    final key = jsonEncode(json);
    final id = json['id'] as String?;
    return switch (json['kind']) {
      'permission' => PermissionRequest(
        key,
        id: id,
        tool: json['tool'] as String? ?? '',
        summary: json['summary'] as String? ?? '',
        options: [for (final option in json['options'] as List) '$option'],
      ),
      'question' => QuestionRequest(
        key,
        id: id,
        questions: [
          for (final question in (json['questions'] as List).cast<Map>())
            RequestQuestion(
              question: question['question'] as String,
              header: question['header'] as String?,
              multi: question['multi'] as bool? ?? false,
              options: [
                for (final option in (question['options'] as List).cast<Map>())
                  QuestionOption(
                    label: option['label'] as String,
                    description: option['description'] as String?,
                  ),
              ],
            ),
        ],
      ),
      _ => null,
    };
  }

  static TaskList _taskList(Map json, String workspaceId) => TaskList(
    id: json['id'] as int,
    workspaceId: workspaceId,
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

ThreadEntry threadEntry(Map json) => ThreadEntry(
  id: json['id'] as String,
  role: switch (json['role']) {
    'user' => EntryRole.user,
    'tool' => EntryRole.tool,
    _ => EntryRole.assistant,
  },
  text: json['text'] as String? ?? '',
  time: DateTime.tryParse(json['time'] as String? ?? ''),
  tool: json['tool'] as String?,
  summary: json['summary'] as String?,
  error: json['error'] as bool? ?? false,
  files: [
    for (final file in (json['files'] as List? ?? const []).cast<Map>())
      RemoteFile(
        path: file['path'] as String,
        name: file['name'] as String,
        size: file['size'] as int,
        mime: file['mime'] as String? ?? 'application/octet-stream',
      ),
  ],
);

String plainText(String markdown) => markdown
    .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
    .replaceAll(RegExp(r'^\s*(#{1,6}\s+|>\s*|[-*+]\s+)'), '')
    .replaceAll(RegExp(r'\*\*|~~|`'), '')
    .replaceAll(RegExp(r'(?<!\w)__|__(?!\w)'), '')
    .replaceAll(RegExp(r'(?<![\w*])\*(?=\S)|(?<=\S)\*(?![\w*])'), '');
