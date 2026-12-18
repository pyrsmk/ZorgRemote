import 'model.dart';

int attentionGroup(Agent agent) {
  if (agent.isWaiting) return 0;
  if (agent.isFinishedUnread) return 1;
  if (agent.state == AgentState.working) return 2;
  if (agent.isAsleep) return 4;
  return 3;
}

List<Agent> byAttention(Iterable<Agent> agents) {
  return agents.toList()..sort((a, b) {
    final group = attentionGroup(a).compareTo(attentionGroup(b));
    if (group != 0) return group;
    return a.label.toLowerCase().compareTo(b.label.toLowerCase());
  });
}
