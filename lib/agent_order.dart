import 'model.dart';

int attentionGroup(Agent agent) {
  if (agent.isWaiting) return 0;
  if (agent.isFinishedUnread) return 1;
  if (agent.state == AgentState.working) return 2;
  if (agent.isAsleep) return 4;
  return 3;
}

List<Agent> byAttention(Iterable<Agent> agents) {
  final ranked = agents.indexed.toList()
    ..sort((a, b) {
      final group = attentionGroup(a.$2).compareTo(attentionGroup(b.$2));
      if (group != 0) return group;
      final label = a.$2.label.toLowerCase().compareTo(
        b.$2.label.toLowerCase(),
      );
      if (label != 0) return label;
      return a.$1.compareTo(b.$1);
    });
  return [for (final (_, agent) in ranked) agent];
}
