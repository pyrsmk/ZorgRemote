import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const _monospace = TextStyle(
  fontFamily: 'monospace',
  fontSize: 12,
  height: 1.4,
);

class AgentScreen extends StatefulWidget {
  const AgentScreen({super.key, required this.agentId});

  final String agentId;

  @override
  State<AgentScreen> createState() => _AgentScreenState();
}

class _AgentScreenState extends State<AgentScreen> {
  final _message = TextEditingController();
  final _expanded = <ToolAction>{};

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final agent = session.agent(widget.agentId);
    if (agent == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This agent is closed.')),
      );
    }
    if (agent.unread) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => session.markRead(agent.id),
      );
    }
    final colors = Catppuccin.of(context);
    final workspace = session.workspace(agent.workspaceId);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: session.reachable ? () => _rename(agent) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(agent.name, overflow: TextOverflow.ellipsis),
              Row(
                children: [
                  StateDot(agent, size: 8),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      [?workspace?.name, stateLabel(agent)].join(' · '),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.subtext0),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          MoreMenu(
            actions: {
              'Compact': () => session.compact(agent.id),
              'Clear': () => session.clear(agent.id),
              'Close': () async {
                final navigator = Navigator.of(context);
                if (await closeAgent(context, agent)) navigator.pop();
              },
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: [
                for (final entry in agent.thread.reversed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _entry(agent, entry),
                  ),
              ],
            ),
          ),
          _composer(agent),
        ],
      ),
    );
  }

  Widget _entry(Agent agent, ThreadEntry entry) {
    return switch (entry) {
      UserMessage(:final text) => _UserBubble(text),
      AgentMessage(:final text) => SelectableText(text),
      ToolAction() => _ToolActionView(
        entry,
        expanded: _expanded.contains(entry),
        onToggle: () => setState(() {
          if (!_expanded.remove(entry)) _expanded.add(entry);
        }),
      ),
      PermissionRequest() => _ChoiceCard(
        title: entry.prompt,
        detail: entry.detail,
        options: entry.options,
        answer: entry.answer,
        onChoose: (option) =>
            ZorgScope.of(context).answerPermission(agent.id, entry, option),
      ),
      Question() => _ChoiceCard(
        title: entry.question,
        options: entry.options,
        answer: entry.answer,
        onChoose: (option) =>
            ZorgScope.of(context).answerQuestion(agent.id, entry, option),
      ),
      Notice(:final text) => Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: Catppuccin.of(context).subtext0,
          ),
        ),
      ),
    };
  }

  Widget _composer(Agent agent) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    final working = agent.state == AgentState.working;
    return Material(
      color: colors.mantle,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _message,
                  enabled: session.reachable,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Write to the agent',
                    border: InputBorder.none,
                  ),
                ),
              ),
              if (working)
                IconButton.filled(
                  tooltip: 'Stop',
                  icon: const Icon(Icons.stop),
                  onPressed: session.reachable
                      ? () => session.stop(agent.id)
                      : null,
                )
              else
                ListenableBuilder(
                  listenable: _message,
                  builder: (context, _) => IconButton.filled(
                    tooltip: 'Send',
                    icon: const Icon(Icons.send),
                    onPressed:
                        session.reachable &&
                            agent.state == AgentState.idle &&
                            _message.text.trim().isNotEmpty
                        ? () => _send(agent)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _send(Agent agent) {
    ZorgScope.of(context).send(agent.id, _message.text.trim());
    _message.clear();
  }

  Future<void> _rename(Agent agent) async {
    final session = ZorgScope.of(context);
    final name = await askName(
      context,
      title: 'Rename the agent',
      action: 'Rename',
      initial: agent.name,
    );
    if (name != null) session.renameAgent(agent.id, name);
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Catppuccin.of(context).surface0,
            borderRadius: BorderRadius.circular(16),
          ),
          child: SelectableText(text),
        ),
      ),
    );
  }
}

class _ToolActionView extends StatelessWidget {
  const _ToolActionView(
    this.action, {
    required this.expanded,
    required this.onToggle,
  });

  final ToolAction action;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final detail = action.detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: detail == null ? null : onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Icon(
                  detail == null
                      ? Icons.circle
                      : expanded
                      ? Icons.expand_more
                      : Icons.chevron_right,
                  size: detail == null ? 6 : 18,
                  color: colors.overlay0,
                ),
                SizedBox(width: detail == null ? 12 : 6),
                Expanded(
                  child: Text(
                    action.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.subtext0),
                  ),
                ),
                if (detail is DiffDetail) ...[
                  Text(
                    '+${detail.added}',
                    style: TextStyle(color: colors.green),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '−${detail.removed}',
                    style: TextStyle(color: colors.red),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (expanded && detail != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.mantle,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: switch (detail) {
                DiffDetail(:final lines) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in lines)
                      Text(
                        line,
                        style: _monospace.copyWith(
                          color: _lineColor(colors, line),
                        ),
                      ),
                  ],
                ),
                OutputDetail(:final text) => Text(text, style: _monospace),
              },
            ),
          ),
      ],
    );
  }

  Color _lineColor(Catppuccin colors, String line) {
    if (line.startsWith('@@')) return colors.mauve;
    if (line.startsWith('+')) return colors.green;
    if (line.startsWith('-')) return colors.red;
    return colors.text;
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    this.detail,
    required this.options,
    required this.answer,
    required this.onChoose,
  });

  final String title;
  final String? detail;
  final List<String> options;
  final String? answer;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final reachable = ZorgScope.of(context).reachable;
    final pending = answer == null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.mantle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: pending ? colors.peach : colors.surface0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (detail case final detail?) ...[
            const SizedBox(height: 8),
            Text(detail, style: _monospace),
          ],
          const SizedBox(height: 12),
          if (pending)
            for (final option in options)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton(
                  onPressed: reachable ? () => onChoose(option) : null,
                  child: Text(option, textAlign: TextAlign.center),
                ),
              )
          else
            Row(
              children: [
                Icon(Icons.check, size: 16, color: colors.subtext0),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    answer!,
                    style: TextStyle(color: colors.subtext0),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
