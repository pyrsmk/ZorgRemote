import 'dart:async';
import 'dart:io';

import 'package:zorg_remote/connection.dart';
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

  List<Frame> get commands =>
      sent.where((frame) => frame['type'] == 'command').toList();

  Frame get lastCommand => commands.last;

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
}) => {
  'id': id,
  'workspace': workspace,
  'name': name,
  'state': state,
  'unread': unread,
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
    agentFrame('zorg-review', 'zorg', 'Review'),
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
  };
}
