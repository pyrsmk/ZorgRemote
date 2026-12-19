import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'agent_order.dart';
import 'agent_screen.dart';
import 'model.dart';
import 'theme.dart';
import 'widgets.dart';

class AgentList extends StatelessWidget {
  const AgentList({super.key, required this.agents, this.onOpen});

  final Iterable<Agent> agents;
  final ValueChanged<Agent>? onOpen;

  @override
  Widget build(BuildContext context) {
    final sorted = alphabetically(agents);
    if (sorted.isEmpty) {
      return Center(
        child: Text(
          'No agent',
          style: TextStyle(color: Catppuccin.of(context).subtext0),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final agent in sorted)
          AgentTile(key: ValueKey(agent.id), agent: agent, onOpen: onOpen),
      ],
    );
  }
}

class AgentTile extends StatelessWidget {
  const AgentTile({super.key, required this.agent, this.onOpen});

  final Agent agent;
  final ValueChanged<Agent>? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final emphasized = agent.isWaiting || agent.isFinishedUnread;
    return ListTile(
      leading: StateIcon(agent),
      minLeadingWidth: 20,
      horizontalTitleGap: 14,
      title: Row(
        children: [
          Expanded(
            child: Text(
              agent.label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
                color: agent.isAsleep ? colors.overlay1 : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            stateLabel(agent),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: agent.isAsleep
                  ? colors.overlay0
                  : colors.stateColor(agent),
            ),
          ),
        ],
      ),
      subtitle: agent.summary.isEmpty
          ? null
          : Text(
              agent.summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: switch (agent) {
                Agent(isWaiting: true) => TextStyle(color: colors.yellow),
                Agent(isFailed: true) => TextStyle(color: colors.red),
                _ => null,
              },
            ),
      onTap: () => onOpen != null
          ? onOpen!(agent)
          : Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => AgentScreen(agentId: agent.id),
              ),
            ),
      onLongPress: () => showActions(
        context,
        title: agent.label,
        actions: {
          'Close': (icon: LucideIcons.x, run: () => closeAgent(context, agent)),
        },
      ),
    );
  }
}
