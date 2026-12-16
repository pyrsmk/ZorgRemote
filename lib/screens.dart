import 'package:material_ui/material_ui.dart';

import 'agent_list.dart';
import 'agent_order.dart';
import 'agent_screen.dart';
import 'model.dart';
import 'pairing_screen.dart';
import 'session.dart';
import 'settings_screen.dart';
import 'task_screens.dart';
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
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    final paired = session.pairing != null;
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
                  paired
                      ? 'Start syncing to follow and drive the agents of Zorg.'
                      : 'Run “Pair Phone” in Zorg, then scan its QR code.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.subtext0),
                ),
                if (session.refusal case final refusal?) ...[
                  const SizedBox(height: 16),
                  Text(
                    refusal,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.red),
                  ),
                ],
                const SizedBox(height: 24),
                if (paired) ...[
                  FilledButton.icon(
                    onPressed: session.startSync,
                    icon: const Icon(Icons.sync),
                    label: const Text('Start syncing'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => scanPairing(context),
                    child: const Text('Pair again'),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: () => scanPairing(context),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Scan the QR code'),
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
          const SettingsScreen(),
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
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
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
      appBar: AppBar(title: const Text('Activity')),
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
    final colors = Catppuccin.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workspaces'),
        actions: [
          IconButton(
            tooltip: 'Open workspace',
            icon: const Icon(Icons.add),
            onPressed: session.reachable && session.closedWorkspaces.isNotEmpty
                ? () => pickWorkspace(context)
                : null,
          ),
        ],
      ),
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
}

class WorkspaceCard extends StatelessWidget {
  const WorkspaceCard({super.key, required this.workspace});

  final Workspace workspace;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final agents = byAttention(session.agentsOf(workspace.id));
    final colors = Catppuccin.of(context);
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
              if (!workspace.running)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Asleep',
                    child: Icon(
                      Icons.bedtime_outlined,
                      size: 16,
                      color: colors.overlay0,
                    ),
                  ),
                ),
              for (final agent in agents)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: StateDot(agent),
                ),
              MoreMenu(
                actions: {'Close': () => session.closeWorkspace(workspace.id)},
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> pickWorkspace(BuildContext context) async {
  final session = ZorgScope.of(context);
  final id = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _WorkspacePicker(),
  );
  if (id != null) session.openWorkspace(id);
}

class _WorkspacePicker extends StatelessWidget {
  const _WorkspacePicker();

  @override
  Widget build(BuildContext context) {
    final entries = ZorgScope.of(context).closedWorkspaces;
    final colors = Catppuccin.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Open workspace',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                for (final entry in entries)
                  ListTile(
                    leading: Icon(
                      Icons.folder_outlined,
                      color: colors.overlay0,
                    ),
                    title: Text(entry.name, overflow: TextOverflow.ellipsis),
                    subtitle: entry.folders.isEmpty
                        ? null
                        : Text(
                            entry.folders.join(' · '),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: colors.subtext0),
                          ),
                    onTap: () => Navigator.of(context).pop(entry.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final workspace = session.workspace(widget.workspaceId);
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
          ListenableBuilder(
            listenable: _tabs,
            builder: (context, _) => switch (_tabs.index) {
              0 => IconButton(
                tooltip: 'New agent',
                icon: const Icon(Icons.add),
                onPressed: session.reachable ? _startAgent : null,
              ),
              1 => IconButton(
                tooltip: 'New task list',
                icon: const Icon(Icons.add),
                onPressed: session.reachable
                    ? () => createTaskList(context, widget.workspaceId)
                    : null,
              ),
              _ => const SizedBox.shrink(),
            },
          ),
          MoreMenu(
            actions: {
              'Close': () {
                session.closeWorkspace(workspace.id);
                Navigator.of(context).pop();
              },
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Agents'),
            Tab(text: 'Todos'),
            Tab(text: 'Projects'),
          ],
        ),
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                AgentList(agents: session.agentsOf(widget.workspaceId)),
                TaskListsView(workspaceId: widget.workspaceId),
                ProjectList(projects: workspace.projects),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startAgent() async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final agentId = await ZorgScope.of(context).startAgent(widget.workspaceId);
    if (agentId == null) return;
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => AgentScreen(agentId: agentId)),
    );
  }
}

class ProjectList extends StatelessWidget {
  const ProjectList({super.key, required this.projects});

  final List<Project> projects;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    if (projects.isEmpty) {
      return Center(
        child: Text('No project', style: TextStyle(color: colors.subtext0)),
      );
    }
    return ListView.separated(
      itemCount: projects.length,
      separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
      itemBuilder: (context, index) {
        final project = projects[index];
        return ListTile(
          leading: Icon(Icons.folder_outlined, color: colors.overlay0),
          title: Text(project.name, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            project.folder,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.subtext0),
          ),
          trailing: project.branch == null
              ? null
              : ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.call_split, size: 14, color: colors.mauve),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          project.branch!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: colors.mauve),
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
