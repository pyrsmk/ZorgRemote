import 'package:material_ui/material_ui.dart';

import 'agent_list.dart';
import 'agent_order.dart';
import 'agent_screen.dart';
import 'model.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class RootScreen extends StatelessWidget {
  const RootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ZorgScope.of(context).syncing
        ? const HomeScreen()
        : const WelcomeScreen();
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sync_disabled, size: 48, color: colors.overlay0),
                const SizedBox(height: 16),
                Text(
                  'Zorg Remote',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Start syncing to follow and drive the agents of Zorg.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.subtext0),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: ZorgScope.of(context).startSync,
                  icon: const Icon(Icons.sync),
                  label: const Text('Start syncing'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _workspacesNavigator = GlobalKey<NavigatorState>();
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          const ActivityScreen(),
          NavigatorPopHandler<void>(
            enabled: _tab == 1,
            onPopWithResult: (_) =>
                _workspacesNavigator.currentState!.maybePop(),
            child: Navigator(
              key: _workspacesNavigator,
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => const WorkspacesScreen(),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bolt), label: 'Activity'),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            label: 'Workspaces',
          ),
        ],
      ),
    );
  }
}

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          IconButton(
            tooltip: 'Stop syncing',
            icon: Icon(
              session.reachable ? Icons.sync : Icons.sync_problem,
              color: session.reachable
                  ? Catppuccin.of(context).green
                  : Catppuccin.of(context).peach,
            ),
            onPressed: session.stopSync,
          ),
        ],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: AgentList(agents: session.agents, showWorkspace: true),
          ),
        ],
      ),
    );
  }
}

class WorkspacesScreen extends StatelessWidget {
  const WorkspacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workspaces'),
        actions: [
          IconButton(
            tooltip: 'New workspace',
            icon: const Icon(Icons.add),
            onPressed: session.reachable ? () => _create(context) : null,
          ),
        ],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                for (final workspace in session.workspaces)
                  WorkspaceCard(workspace: workspace),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final session = ZorgScope.of(context);
    final name = await askName(
      context,
      title: 'New workspace',
      action: 'Create',
    );
    if (name != null) session.createWorkspace(name);
  }
}

class WorkspaceCard extends StatelessWidget {
  const WorkspaceCard({super.key, required this.workspace});

  final Workspace workspace;

  @override
  Widget build(BuildContext context) {
    final agents = byAttention(ZorgScope.of(context).agentsOf(workspace.id));
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => WorkspaceScreen(workspaceId: workspace.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  workspace.name,
                  style: Theme.of(context).textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final agent in agents)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: StateDot(agent),
                ),
              MoreMenu(
                actions: {'Close': () => closeWorkspace(context, workspace)},
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WorkspaceScreen extends StatelessWidget {
  const WorkspaceScreen({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final workspace = session.workspace(workspaceId);
    if (workspace == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This workspace is closed.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(workspace.name),
        actions: [
          IconButton(
            tooltip: 'New agent',
            icon: const Icon(Icons.add),
            onPressed: session.reachable ? () => _startAgent(context) : null,
          ),
          MoreMenu(
            actions: {
              'Close': () async {
                final navigator = Navigator.of(context);
                if (await closeWorkspace(context, workspace)) navigator.pop();
              },
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(child: AgentList(agents: session.agentsOf(workspaceId))),
        ],
      ),
    );
  }

  void _startAgent(BuildContext context) {
    final agent = ZorgScope.of(context).startAgent(workspaceId);
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => AgentScreen(agentId: agent.id)),
    );
  }
}
