import 'model.dart';
import 'session.dart';

ZorgSession demoSession() {
  return ZorgSession(
    workspaces: [
      Workspace(
        id: 'zorg',
        name: 'Zorg',
        projects: const [
          Project(name: 'Zorg', folder: '~/Dev/Zorg', branch: 'main'),
          Project(
            name: 'catppuccin-zed',
            folder: '~/Dev/catppuccin-zed',
            branch: 'main',
          ),
        ],
      ),
      Workspace(
        id: 'remote',
        name: 'Zorg Remote',
        projects: const [
          Project(
            name: 'ZorgRemote',
            folder: '~/Dev/ZorgRemote',
            branch: 'main',
          ),
        ],
      ),
      Workspace(
        id: 'blog',
        name: 'Blog',
        projects: const [
          Project(
            name: 'blog',
            folder: '~/Dev/blog',
            branch: 'draft/zorg-remote',
          ),
          Project(name: 'notes', folder: '~/Documents/notes'),
        ],
      ),
    ],
    taskLists: [
      TaskList(
        id: 'zorg-todo',
        workspaceId: 'zorg',
        name: 'TODO',
        tasks: [
          Task(
            'Ask before closing the terminal of an agent waiting for a permission.',
            reference: 'crates/zorg_terminal_tab/src/tab.rs:878-886',
          ),
          Task('Share one system watch per folder.'),
          Task('Document the sandbox paths in the README.', done: true),
        ],
      ),
      TaskList(
        id: 'zorg-optimizations',
        workspaceId: 'zorg',
        name: 'Optimizations',
        tasks: [
          Task('Cache the rendering of the status bar.', done: true),
          Task('Measure only the diff lines that may wrap.', done: true),
        ],
      ),
      TaskList(
        id: 'remote-launch',
        workspaceId: 'remote',
        name: 'Launch',
        tasks: [
          Task('Pair with Zorg by a QR code.'),
          Task('Adapt the Catppuccin themes.', done: true),
        ],
      ),
    ],
    agents: [
      Agent(
        id: 'zorg-tests',
        workspaceId: 'zorg',
        name: 'Claude 2',
        state: AgentState.waitingForPermission,
        thread: [
          UserMessage(
            'Ask before closing the terminal of an agent waiting for a permission.',
          ),
          AgentMessage(
            'The close confirmation only covers working agents. I will add the waiting case.',
          ),
          ToolAction('Read tab.rs'),
          ToolAction(
            'Edited tab.rs',
            detail: DiffDetail([
              '@@ -878,7 +878,10 @@',
              ' Some(ClaudeState::Working) => {',
              '     "An agent is working in this terminal."',
              ' }',
              '-Some(_) => return None,',
              '+Some(ClaudeState::WaitingForPermission) => {',
              '+    "An agent is waiting for a permission."',
              '+}',
              '+Some(ClaudeState::Idle | ClaudeState::Resuming) => return None,',
            ]),
          ),
          PermissionRequest(
            'Run the tests of zorg_terminal_tab?',
            detail: 'run test zorg_terminal_tab',
            options: [
              'Yes',
              "Yes, and don't ask again for run test commands",
              'No, and tell Claude what to do differently',
            ],
          ),
        ],
      ),
      Agent(
        id: 'zorg-docs',
        workspaceId: 'zorg',
        name: 'Docs',
        unread: true,
        thread: [
          UserMessage('Document the sandbox paths in the README.'),
          ToolAction(
            'Edited README.md',
            detail: DiffDetail([
              '@@ -212,3 +212,5 @@',
              ' ## Sandbox',
              '+',
              '+Confined terminals write only in their projects.',
            ]),
          ),
          AgentMessage(
            'The README now lists the writable, secret and readable paths.',
          ),
        ],
      ),
      Agent(
        id: 'zorg-watch',
        workspaceId: 'zorg',
        name: 'Claude 1',
        state: AgentState.working,
        thread: [
          UserMessage('Share one system watch per folder.'),
          ToolAction('Searched for "FsWatch"'),
          ToolAction(
            'Ran run test zorg_workspace',
            detail: OutputDetail(
              'running 214 tests\n'
              'test fs_watch::shares_one_watch_per_place ... ok\n'
              'test result: ok. 214 passed; 0 failed',
            ),
          ),
          AgentMessage(
            'The tests pass. I am now checking the repository watch.',
          ),
        ],
      ),
      Agent(
        id: 'zorg-review',
        workspaceId: 'zorg',
        name: 'Review',
        thread: [
          UserMessage('Review the last commit.'),
          AgentMessage(
            'Nothing to report: the change is small and covered by a test.',
          ),
        ],
      ),
      Agent(
        id: 'remote-ui',
        workspaceId: 'remote',
        name: 'UI',
        state: AgentState.waitingForAnswer,
        thread: [
          UserMessage('Build the agent screen.'),
          Question(
            'Where should the stop button go?',
            options: ['In place of the send button', 'In the app bar'],
          ),
        ],
      ),
      Agent(
        id: 'remote-theme',
        workspaceId: 'remote',
        name: 'Theme',
        thread: [
          UserMessage('Adapt the Catppuccin themes.'),
          AgentMessage(
            'Latte and Mocha follow the light and dark modes of the phone.',
          ),
        ],
      ),
      Agent(
        id: 'blog-draft',
        workspaceId: 'blog',
        name: 'Draft',
        state: AgentState.working,
        thread: [
          UserMessage('Draft a post about Zorg Remote.'),
          ToolAction('Created posts/zorg-remote.md'),
        ],
      ),
    ],
  );
}
