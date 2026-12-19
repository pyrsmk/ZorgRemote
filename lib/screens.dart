import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'agent_list.dart';
import 'agent_screen.dart';
import 'pairing_screen.dart';
import 'session.dart';
import 'settings_screen.dart';
import 'task_screens.dart';
import 'theme.dart';
import 'usage_screen.dart';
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
                Icon(LucideIcons.bot, size: 56, color: colors.indigo),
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
                    icon: const Icon(LucideIcons.refreshCw, size: 18),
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
                    icon: const Icon(LucideIcons.scanQrCode, size: 18),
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
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          AgentsScreen(),
          TodosScreen(),
          UsageScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        destinations: const [
          NavigationDestination(icon: Icon(LucideIcons.bot), label: 'Agents'),
          NavigationDestination(
            icon: Icon(LucideIcons.listTodo),
            label: 'Todos',
          ),
          NavigationDestination(icon: Icon(LucideIcons.gauge), label: 'Usage'),
          NavigationDestination(
            icon: Icon(LucideIcons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class AgentsScreen extends StatelessWidget {
  const AgentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const ScreenTitle(LucideIcons.bot, 'Agents'),
        actions: [
          IconButton(
            tooltip: 'New agent',
            icon: const Icon(LucideIcons.plus),
            onPressed: session.reachable && session.catalog.isNotEmpty
                ? () => startAgent(context)
                : null,
          ),
        ],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(child: AgentList(agents: session.agents)),
        ],
      ),
    );
  }
}

Future<void> startAgent(BuildContext context) async {
  final session = ZorgScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final workspaceId = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _WorkspacePicker(),
  );
  if (workspaceId == null) return;
  final agentId = await session.startAgent(workspaceId);
  if (agentId == null) return;
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => AgentScreen(agentId: agentId)),
  );
}

class _WorkspacePicker extends StatelessWidget {
  const _WorkspacePicker();

  @override
  Widget build(BuildContext context) {
    final entries = ZorgScope.of(context).catalog;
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
              'New agent in',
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
                    leading: const Icon(LucideIcons.folder),
                    title: Text(entry.name, overflow: TextOverflow.ellipsis),
                    subtitle: entry.folders.isEmpty
                        ? null
                        : Text(
                            entry.folders.join(' · '),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: monospace,
                              fontSize: 12,
                            ),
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
