import 'dart:async';
import 'dart:io';

import 'package:zorg_remote/connection.dart';
import 'package:zorg_remote/files.dart';
import 'package:zorg_remote/protocol.dart';

const testPairing = Pairing(host: '100.64.0.1', port: 7676, token: 'secret');

class FakeConnection implements ZorgConnection {
  final _incoming = StreamController<Frame>(sync: true);
  final sent = <Frame>[];
  bool closed = false;

  @override
  Stream<Frame> get frames => _incoming.stream;

  @override
  void send(Frame frame) => sent.add(frame);

  @override
  Future<void> close() async {
    closed = true;
    unawaited(_incoming.close());
  }

  void receive(Frame frame) => _incoming.add(frame);

  void drop() => unawaited(_incoming.close());

  List<Frame> get commands => [
    for (final frame in sent)
      if (frame['type'] == 'command') {...frame}..remove('call'),
  ];

  List<String?> get calls => [
    for (final frame in sent)
      if (frame['type'] == 'command') frame['call'] as String?,
  ];

  Frame get lastCommand => commands.last;

  Frame lastOf(String command) =>
      commands.lastWhere((frame) => frame['command'] == command);

  void answer(Frame command, {String? error, Frame extra = const {}}) =>
      receive({
        'type': 'result',
        'id': command['id'],
        'error': error,
        ...extra,
      });
}

class FakeZorg {
  final connections = <FakeConnection>[];
  bool reachable = true;

  Future<ZorgConnection> connect(Pairing pairing) async {
    if (!reachable) throw const SocketException('unreachable');
    final connection = FakeConnection();
    connections.add(connection);
    return connection;
  }

  FakeConnection get last => connections.last;
}

Frame agentFrame(
  String id,
  String workspace,
  String name, {
  String state = 'idle',
  bool unread = false,
  String? error,
  String? model,
  String? effort,
  bool ultracode = false,
}) => {
  'id': id,
  'workspace': workspace,
  'name': name,
  'state': state,
  'unread': unread,
  'error': ?error,
  'model': ?model,
  'effort': ?effort,
  if (ultracode) 'ultracode': true,
};

Frame taskFrame(int id, String text, {bool done = false, String? reference}) =>
    {'id': id, 'text': text, 'done': done, 'reference': reference};

class DemoState {
  final workspaces = <Frame>[
    {
      'id': 'zorg',
      'name': 'Zorg',
      'running': true,
      'projects': [
        {'name': 'Zorg', 'folder': '~/Dev/Zorg', 'branch': 'main'},
        {
          'name': 'catppuccin-zed',
          'folder': '~/Dev/catppuccin-zed',
          'branch': 'main',
        },
      ],
    },
    {
      'id': 'remote',
      'name': 'Zorg Remote',
      'running': true,
      'projects': [
        {'name': 'ZorgRemote', 'folder': '~/Dev/ZorgRemote', 'branch': 'main'},
      ],
    },
    {
      'id': 'blog',
      'name': 'Blog',
      'running': true,
      'projects': [
        {'name': 'blog', 'folder': '~/Dev/blog', 'branch': 'draft/zorg-remote'},
        {'name': 'notes', 'folder': '~/Documents/notes', 'branch': null},
      ],
    },
    {
      'id': 'notes',
      'name': 'Notes',
      'running': false,
      'projects': [
        {'name': 'notes', 'folder': '~/Documents/notes', 'branch': null},
      ],
    },
    {
      'id': 'site',
      'name': 'Website',
      'running': false,
      'projects': [
        {'name': 'site', 'folder': '~/Dev/site', 'branch': 'main'},
      ],
    },
  ];

  final open = ['zorg', 'remote', 'blog', 'notes'];

  final agents = <Frame>[
    agentFrame(
      'zorg-tests',
      'zorg',
      'Claude 2',
      state: 'waiting_for_permission',
    ),
    agentFrame('zorg-docs', 'zorg', 'Docs', unread: true),
    agentFrame('zorg-watch', 'zorg', 'Claude 1', state: 'working'),
    agentFrame(
      'zorg-review',
      'zorg',
      'Review',
      model: 'Opus 5.5',
      effort: 'high',
    ),
    agentFrame('remote-ui', 'remote', 'UI', state: 'waiting_for_permission'),
    agentFrame('remote-theme', 'remote', 'Theme'),
    agentFrame('blog-draft', 'blog', 'Draft', state: 'working'),
    agentFrame('notes-sort', 'notes', 'Sorter', state: 'asleep'),
  ];

  final taskLists = <Frame>[
    {
      'id': 1,
      'workspace': 'zorg',
      'name': 'TODO',
      'tasks': [
        taskFrame(
          1,
          'Ask before closing the terminal of an agent waiting for a permission.',
          reference: 'crates/zorg_terminal_tab/src/tab.rs:878-886',
        ),
        taskFrame(2, 'Share one system watch per folder.'),
        taskFrame(3, 'Document the README.', done: true),
      ],
    },
    {
      'id': 2,
      'workspace': 'zorg',
      'name': 'Optimizations',
      'tasks': [
        taskFrame(1, 'Cache the rendering of the status bar.', done: true),
      ],
    },
    {
      'id': 1,
      'workspace': 'remote',
      'name': 'Launch',
      'tasks': [
        taskFrame(1, 'Pair with Zorg by a QR code.'),
        taskFrame(2, 'Adapt the Catppuccin themes.', done: true),
      ],
    },
  ];

  Frame? usage;

  Frame agent(String id) => agents.firstWhere((agent) => agent['id'] == id);

  Frame frame() => {
    'type': 'state',
    'catalog': [
      for (final workspace in workspaces)
        {
          'id': workspace['id'],
          'name': workspace['name'],
          'folders': [
            for (final project in workspace['projects'] as List)
              (project as Map)['folder'],
          ],
        },
    ],
    'workspaces': [
      for (final id in open)
        for (final workspace in workspaces)
          if (workspace['id'] == id)
            {
              ...workspace,
              'agents': [
                for (final agent in agents)
                  if (agent['workspace'] == id) {...agent}..remove('workspace'),
              ],
              'task_lists': [
                for (final list in taskLists)
                  if (list['workspace'] == id) {...list}..remove('workspace'),
              ],
            },
    ],
    'usage': usage,
  };
}

class FakeFilePlatform implements FilePlatform {
  final _shared = StreamController<List<LocalFile>>.broadcast(sync: true);
  var images = <LocalFile>[];
  var files = <LocalFile>[];
  final installed = <String>[];
  final saved = <({String path, String name, String mime})>[];
  final opened = <String>[];
  bool installAllowed = true;
  bool canOpen = true;

  @override
  Future<List<LocalFile>> pickImages() async => images;

  @override
  Future<List<LocalFile>> pickFiles() async => files;

  @override
  Stream<List<LocalFile>> get shared => _shared.stream;

  void share(List<LocalFile> files) => _shared.add(files);

  @override
  Future<InstallResult> install(String path) async {
    if (!installAllowed) return InstallResult.needsPermission;
    installed.add(path);
    return InstallResult.started;
  }

  @override
  Future<String> saveToDownloads(
    String path, {
    required String name,
    required String mime,
  }) async {
    saved.add((path: path, name: name, mime: mime));
    return 'content://downloads/$name';
  }

  @override
  Future<bool> open(String uri, {required String mime}) async {
    if (canOpen) opened.add(uri);
    return canOpen;
  }

  @override
  Future<bool> openLink(String url) async {
    if (canOpen) opened.add(url);
    return canOpen;
  }
}

Frame threadFrame(
  String agent,
  List<Frame> entries, {
  bool reset = true,
  bool truncated = false,
}) => {
  'type': 'thread',
  'agent': agent,
  'entries': entries,
  'reset': reset,
  'truncated': truncated,
};

Frame userEntry(String id, String text) => {
  'id': id,
  'role': 'user',
  'text': text,
  'time': '2026-12-16T10:00:00Z',
};

Frame assistantEntry(String id, String text, {List<Frame> files = const []}) =>
    {
      'id': id,
      'role': 'assistant',
      'text': text,
      'time': '2026-12-16T10:00:01Z',
      'files': files,
    };

Frame toolEntry(String id, String tool, String summary, {bool error = false}) =>
    {
      'id': id,
      'role': 'tool',
      'text': '',
      'time': '2026-12-16T10:00:02Z',
      'tool': tool,
      'summary': summary,
      'error': error,
    };

Frame fileFrame(String path, int size, String mime) => {
  'path': path,
  'name': path.split('/').last,
  'size': size,
  'mime': mime,
};
