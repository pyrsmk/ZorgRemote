import 'package:flutter_test/flutter_test.dart';
import 'package:zorg_remote/agent_order.dart';
import 'package:zorg_remote/model.dart';

Agent agent(
  String name, {
  AgentState state = AgentState.idle,
  bool unread = false,
}) =>
    Agent(id: name, workspaceId: 'w', name: name, state: state, unread: unread);

void main() {
  test('agents come in the alphabetical order of their label, whatever their state', () {
    final agents = [
      agent('idle b'),
      agent('working', state: AgentState.working),
      agent('Idle a'),
      agent('finished', unread: true),
      agent('question', state: AgentState.waitingForAnswer),
      agent('permission', state: AgentState.waitingForPermission),
    ];

    expect(alphabetically(agents).map((agent) => agent.name), [
      'finished',
      'Idle a',
      'idle b',
      'permission',
      'question',
      'working',
    ]);
  });

  test('agents of one workspace keep the order of Zorg', () {
    Agent named(String id) =>
        Agent(id: id, workspaceId: 'w', name: id, label: 'Zorg');
    final agents = [
      for (final id in ['c', 'a', 'b', 'd', 'e']) named(id),
    ];

    expect(alphabetically(agents).map((agent) => agent.id), [
      'c',
      'a',
      'b',
      'd',
      'e',
    ]);
  });
}
