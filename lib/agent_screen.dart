import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'file_views.dart';
import 'model.dart';
import 'request_card.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class AgentScreen extends StatefulWidget {
  const AgentScreen({super.key, required this.agentId});

  final String agentId;

  @override
  State<AgentScreen> createState() => _AgentScreenState();
}

class _AgentScreenState extends State<AgentScreen> {
  final _message = TextEditingController();
  late final ZorgSession _session = ZorgScope.read(context);

  @override
  void initState() {
    super.initState();
    _session.watch(widget.agentId);
  }

  @override
  void dispose() {
    _session.unwatch(widget.agentId);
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
    final thread = session.thread(agent.id);
    final request = agent.request;
    final entries = thread?.entries ?? const <ThreadEntry>[];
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
            child: thread == null || !thread.received
                ? Center(
                    child: Text(
                      session.reachable ? 'Loading the conversation…' : '',
                      style: TextStyle(color: colors.subtext0),
                    ),
                  )
                : ListView(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (request != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: RequestCard(
                            key: ValueKey(request.key),
                            agentId: agent.id,
                            request: request,
                          ),
                        ),
                      for (final entry in entries.reversed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: EntryView(entry, key: ValueKey(entry.id)),
                        ),
                      if (thread.truncated)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Center(
                            child: Text(
                              'Earlier messages are not shown',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.subtext0,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          _composer(agent),
        ],
      ),
    );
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
                            agent.acceptsMessages &&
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

class EntryView extends StatelessWidget {
  const EntryView(this.entry, {super.key});

  final ThreadEntry entry;

  @override
  Widget build(BuildContext context) {
    final files = entry.files;
    final body = switch (entry.role) {
      EntryRole.user => _UserBubble(entry.text),
      EntryRole.assistant => _AssistantText(entry),
      EntryRole.tool => _ToolLine(entry),
    };
    if (files.isEmpty) return body;
    return Column(
      crossAxisAlignment: entry.role == EntryRole.user
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        body,
        const SizedBox(height: 8),
        for (final file in files.where((file) => file.isImage))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ImageThumbnail(file),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final file in files.where((file) => !file.isImage))
              FileChip(file),
          ],
        ),
      ],
    );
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

class _AssistantText extends StatelessWidget {
  const _AssistantText(this.entry);

  final ThreadEntry entry;

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: entry.text,
      selectable: true,
      styleSheet: markdownStyle(context),
      onTapLink: (text, href, title) {
        final target = href ?? text;
        final file = entry.files
            .where((file) => file.path == target || file.name == target)
            .firstOrNull;
        if (file != null) openRemoteFile(context, file);
      },
    );
  }
}

class _ToolLine extends StatelessWidget {
  const _ToolLine(this.entry);

  final ThreadEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final color = entry.error ? colors.red : colors.subtext0;
    final summary = entry.summary ?? entry.text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(toolIcon(entry.tool), size: 16, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: entry.tool ?? 'Tool',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (summary.isNotEmpty) TextSpan(text: '  $summary'),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

IconData toolIcon(String? tool) => switch (tool) {
  'Bash' || 'BashOutput' || 'KillShell' => Icons.terminal,
  'Read' => Icons.description_outlined,
  'Edit' || 'MultiEdit' || 'Write' || 'NotebookEdit' => Icons.edit_outlined,
  'Grep' || 'Glob' => Icons.search,
  'WebFetch' || 'WebSearch' => Icons.public,
  'Task' || 'Agent' => Icons.smart_toy_outlined,
  'TodoWrite' => Icons.checklist,
  'AskUserQuestion' => Icons.help_outline,
  _ => Icons.build_outlined,
};

MarkdownStyleSheet markdownStyle(BuildContext context) {
  final colors = Catppuccin.of(context);
  final body = TextStyle(color: colors.text, fontSize: 15, height: 1.45);
  TextStyle heading(double size) =>
      body.copyWith(fontSize: size, fontWeight: FontWeight.w600, height: 1.3);
  return MarkdownStyleSheet(
    p: body,
    a: body.copyWith(color: colors.blue),
    em: const TextStyle(fontStyle: FontStyle.italic),
    strong: const TextStyle(fontWeight: FontWeight.w600),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    h1: heading(20),
    h2: heading(18),
    h3: heading(16),
    h4: heading(15),
    h5: heading(15),
    h6: heading(15),
    blockquote: body.copyWith(color: colors.subtext0),
    listBullet: body,
    checkbox: body,
    tableHead: body.copyWith(fontWeight: FontWeight.w600),
    tableBody: body,
    tableBorder: TableBorder.all(color: colors.surface1),
    code: body.copyWith(
      fontFamily: 'monospace',
      fontSize: 13,
      backgroundColor: colors.mantle,
    ),
    codeblockPadding: const EdgeInsets.all(10),
    codeblockDecoration: BoxDecoration(
      color: colors.mantle,
      borderRadius: BorderRadius.circular(8),
    ),
    blockquotePadding: const EdgeInsets.only(left: 12),
    blockquoteDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: colors.surface1, width: 3)),
    ),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: colors.surface1)),
    ),
    blockSpacing: 8,
  );
}
