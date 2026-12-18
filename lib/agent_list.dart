import 'package:material_ui/material_ui.dart';

import 'agent_order.dart';
import 'agent_screen.dart';
import 'model.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class AgentList extends StatelessWidget {
  const AgentList({
    super.key,
    required this.agents,
    this.showWorkspace = false,
    this.onOpen,
  });

  final Iterable<Agent> agents;
  final bool showWorkspace;
  final ValueChanged<Agent>? onOpen;

  @override
  Widget build(BuildContext context) {
    final sorted = byAttention(agents);
    if (sorted.isEmpty) {
      return Center(
        child: Text(
          'No agent',
          style: TextStyle(color: Catppuccin.of(context).subtext0),
        ),
      );
    }
    return ListView.separated(
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
      itemBuilder: (context, index) => AgentTile(
        agent: sorted[index],
        showWorkspace: showWorkspace,
        onOpen: onOpen,
      ),
    );
  }
}

class AgentTile extends StatelessWidget {
  const AgentTile({
    super.key,
    required this.agent,
    required this.showWorkspace,
    this.onOpen,
  });

  final Agent agent;
  final bool showWorkspace;
  final ValueChanged<Agent>? onOpen;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    final workspace = session.workspace(agent.workspaceId);
    final emphasized = agent.isWaiting || agent.isFinishedUnread;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      leading: StateDot(agent),
      minLeadingWidth: 10,
      title: Text.rich(
        TextSpan(
          children: [
            if (showWorkspace && workspace != null)
              TextSpan(
                text: '${workspace.name} · ',
                style: TextStyle(color: colors.subtext0),
              ),
            TextSpan(
              text: agent.name,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.w600 : FontWeight.normal,
                color: agent.isAsleep ? colors.overlay0 : null,
              ),
            ),
          ],
        ),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: agent.summary.isEmpty
          ? null
          : Text(
              agent.summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: switch (agent) {
                Agent(isWaiting: true) => TextStyle(color: colors.peach),
                Agent(isFailed: true) => TextStyle(color: colors.red),
                _ => null,
              },
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            stateLabel(agent),
            style: TextStyle(
              color: agent.isAsleep
                  ? colors.overlay0
                  : colors.stateColor(agent),
              fontSize: 12,
            ),
          ),
          MoreMenu(actions: {'Close': () => closeAgent(context, agent)}),
        ],
      ),
      onTap: () => onOpen != null
          ? onOpen!(agent)
          : Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => AgentScreen(agentId: agent.id),
              ),
            ),
    );
  }
}
