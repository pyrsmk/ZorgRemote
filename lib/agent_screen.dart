import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'file_views.dart';
import 'files.dart';
import 'model.dart';
import 'request_card.dart';
import 'session.dart';
import 'spinner.dart';
import 'theme.dart';
import 'widgets.dart';

class AgentScreen extends StatefulWidget {
  const AgentScreen({
    super.key,
    required this.agentId,
    this.attachments = const [],
  });

  final String agentId;
  final List<LocalFile> attachments;

  @override
  State<AgentScreen> createState() => _AgentScreenState();
}

class _AgentScreenState extends State<AgentScreen> {
  final _message = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final ZorgSession _session = ZorgScope.read(context);
  late final RemoteFiles _files;
  late final List<LocalFile> _attachments = [...widget.attachments];
  double? _sending;

  @override
  void initState() {
    super.initState();
    _files = FilesScope.of(context);
    _session.watch(widget.agentId);
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _session.unwatch(widget.agentId);
    _message.dispose();
    _focus.dispose();
    _scroll.dispose();
    for (final file in _attachments) {
      _files.discard(file);
    }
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
    final thread = session.thread(agent.id);
    final request = agent.request;
    final entries = thread?.entries ?? const <ThreadEntry>[];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leading: _BackButton(
          news: session.agents.any(
            (other) => other.id != agent.id && other.isFinishedUnread,
          ),
        ),
        title: Row(
          children: [
            StateIcon(agent),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(agent.label, overflow: TextOverflow.ellipsis),
                  if (agent.modelLine.isNotEmpty)
                    Text(
                      agent.modelLine,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: Catppuccin.of(context).overlay1,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          MoreMenu(
            actions: {
              'Compact': (
                icon: LucideIcons.foldVertical,
                run: () => session.compact(agent.id),
              ),
              'Clear': (
                icon: LucideIcons.eraser,
                run: () => session.clear(agent.id),
              ),
              'Effort': (
                icon: LucideIcons.brain,
                run: () => showActions(
                  context,
                  title: 'Effort',
                  actions: {
                    for (final level in effortLevels)
                      level: (
                        icon: LucideIcons.circle,
                        run: () => session.setEffort(agent.id, level),
                      ),
                  },
                ),
              ),
              'Close': (
                icon: LucideIcons.x,
                run: () async {
                  final navigator = Navigator.of(context);
                  if (await closeAgent(context, agent)) navigator.pop();
                },
              ),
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
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final message in session.outgoing(agent.id).reversed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Opacity(
                            opacity: 0.5,
                            child: _UserBubble(message.text),
                          ),
                        ),
                      if (request != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: RequestCard(
                            key: ValueKey(request.key),
                            agentId: agent.id,
                            request: request,
                          ),
                        ),
                      if (agent.state == AgentState.working && request == null)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: _WorkingLine(),
                        ),
                      for (final group in stackTools(entries).reversed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: EntryView(
                            group,
                            key: ValueKey(group.first.id),
                          ),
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
    final sending = _sending;
    final lit = _focus.hasFocus;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: colors.mantle,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: lit ? colors.indigo : colors.surface1),
            boxShadow: [
              if (lit)
                BoxShadow(
                  color: colors.glow.withValues(alpha: 0.45),
                  blurRadius: 14,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (sending != null)
                  LinearProgressIndicator(value: sending, minHeight: 2),
                if (_attachments.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final file in _attachments)
                          InputChip(
                            avatar: Icon(
                              file.isImage
                                  ? LucideIcons.image
                                  : LucideIcons.file,
                              size: 16,
                            ),
                            label: Text(file.name),
                            onDeleted: sending == null
                                ? () => _detach(file)
                                : null,
                          ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _message,
                  focusNode: _focus,
                  enabled: session.reachable && sending == null,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Write to the agent',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Row(
                    children: [
                      IconButton.outlined(
                        tooltip: 'Attach files',
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          side: BorderSide(color: colors.surface1),
                          foregroundColor: colors.subtext0,
                        ),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        onPressed: session.reachable && sending == null
                            ? _attach
                            : null,
                      ),
                      const Spacer(),
                      ListenableBuilder(
                        listenable: _message,
                        builder: (context, _) {
                          final written =
                              _message.text.trim().isNotEmpty ||
                              _attachments.isNotEmpty;
                          if (!written && agent.state == AgentState.working) {
                            return IconButton.filled(
                              tooltip: 'Stop',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(LucideIcons.square, size: 16),
                              onPressed: session.reachable
                                  ? () => session.stop(agent.id)
                                  : null,
                            );
                          }
                          return IconButton.filled(
                            tooltip: 'Send',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(LucideIcons.arrowUp, size: 18),
                            onPressed:
                                session.reachable &&
                                    agent.acceptsMessages &&
                                    sending == null &&
                                    written
                                ? () => _send(agent)
                                : null,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _attach() async {
    final images = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: false,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.images),
              title: const Text('Photos'),
              onTap: () => Navigator.of(context).pop(true),
            ),
            ListTile(
              leading: const Icon(LucideIcons.folder),
              title: const Text('Files'),
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
    if (images == null) return;
    final picked = images
        ? await _files.platform.pickImages()
        : await _files.platform.pickFiles();
    if (mounted) setState(() => _attachments.addAll(picked));
  }

  void _detach(LocalFile file) {
    setState(() => _attachments.remove(file));
    _files.discard(file);
  }

  Future<void> _send(Agent agent) async {
    final attachments = [..._attachments];
    final paths = <String>[];
    if (attachments.isNotEmpty) setState(() => _sending = 0);
    for (final (index, file) in attachments.indexed) {
      final path = await _files.upload(
        file,
        onProgress: (progress) {
          if (mounted) {
            setState(() => _sending = (index + progress) / attachments.length);
          }
        },
      );
      if (path == null) {
        if (mounted) setState(() => _sending = null);
        return;
      }
      paths.add(path);
    }
    if (!mounted) return;
    final message = _message.text.trim();
    _session.send(
      agent.id,
      [
        if (message.isNotEmpty) message,
        if (paths.isNotEmpty) paths.join('\n'),
      ].join('\n\n'),
    );
    _message.clear();
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    setState(() {
      _attachments.clear();
      _sending = null;
    });
    for (final file in attachments) {
      _files.discard(file);
    }
  }
}

List<List<ThreadEntry>> stackTools(List<ThreadEntry> entries) {
  final groups = <List<ThreadEntry>>[];
  for (final entry in entries) {
    final stack = _stack(entry);
    final last = groups.lastOrNull;
    if (stack != null && last != null && _stack(last.first) == stack) {
      last.add(entry);
    } else {
      groups.add([entry]);
    }
  }
  return groups;
}

IconData? _stack(ThreadEntry entry) {
  if (entry.role != EntryRole.tool) return null;
  final icon = toolIcon(entry.tool);
  return icon == LucideIcons.squareTerminal || icon == LucideIcons.wrench
      ? icon
      : null;
}

class EntryView extends StatelessWidget {
  const EntryView(this.entries, {super.key});

  final List<ThreadEntry> entries;

  @override
  Widget build(BuildContext context) {
    final entry = entries.first;
    final files = [for (final entry in entries) ...entry.files];
    final body = switch (entry.role) {
      EntryRole.user => _UserBubble(entry.text),
      EntryRole.assistant => _AssistantText(entry),
      EntryRole.tool => _ToolLine(entries),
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
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: SelectableText(
            text,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.news});

  final bool news;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => Navigator.maybePop(context),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const BackButtonIcon(),
          if (news) const Positioned(right: -6, top: -6, child: ZorgDot()),
        ],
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
  const _ToolLine(this.entries);

  final List<ThreadEntry> entries;

  String get _title {
    final tools = {for (final entry in entries) entry.tool};
    return tools.length == 1 ? tools.single ?? 'Tool' : 'Tools';
  }

  String get _summary {
    if (entries.length == 1) {
      return entries.single.summary ?? entries.single.text;
    }
    final count = entries.length;
    return toolIcon(entries.first.tool) == LucideIcons.squareTerminal
        ? '$count commands run'
        : '$count calls';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final entry = entries.first;
    final error = entries.last.error;
    final color = error ? colors.red : colors.overlay1;
    final summary = _summary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(toolIcon(entry.tool), size: 15, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: _title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: error ? colors.red : colors.subtext0,
                  ),
                ),
                if (summary.isNotEmpty)
                  TextSpan(
                    text: '  $summary',
                    style: entries.length == 1
                        ? const TextStyle(fontFamily: monospace, fontSize: 12)
                        : null,
                  ),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 13, height: 1.4),
          ),
        ),
      ],
    );
  }
}

class _WorkingLine extends StatelessWidget {
  const _WorkingLine();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const ZorgSpinner(size: 18),
        const SizedBox(width: 10),
        Text(
          'Working…',
          style: TextStyle(
            color: Catppuccin.of(context).subtext0,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

IconData toolIcon(String? tool) => switch (tool) {
  'Bash' || 'BashOutput' || 'KillShell' => LucideIcons.squareTerminal,
  'Read' => LucideIcons.fileText,
  'Edit' || 'MultiEdit' || 'Write' || 'NotebookEdit' => LucideIcons.pencil,
  'Grep' || 'Glob' => LucideIcons.search,
  'WebFetch' || 'WebSearch' => LucideIcons.globe,
  'Task' || 'Agent' => LucideIcons.bot,
  'TodoWrite' => LucideIcons.listTodo,
  'AskUserQuestion' => LucideIcons.circleHelp,
  _ => LucideIcons.wrench,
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
      fontFamily: monospace,
      fontSize: 13,
      backgroundColor: colors.mantle,
    ),
    codeblockPadding: const EdgeInsets.all(12),
    codeblockDecoration: BoxDecoration(
      color: colors.mantle,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: colors.surface0),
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
