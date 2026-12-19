import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'spinner.dart';
import 'theme.dart';

String stateLabel(Agent agent) {
  if (agent.isAsleep) return 'Asleep';
  if (agent.state == AgentState.waitingForPermission) return 'Permission';
  if (agent.state == AgentState.waitingForAnswer) return 'Question';
  if (agent.isFailed) return 'Error';
  if (agent.isFinishedUnread) return 'Finished';
  if (agent.state == AgentState.working) return 'Working';
  return 'Idle';
}

class StateIcon extends StatelessWidget {
  const StateIcon(this.agent, {super.key, this.size = 20});

  final Agent agent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final color = colors.stateColor(agent);
    if (agent.pending) {
      return Tooltip(
        message: 'Waiting for Zorg',
        child: WaitingSpinner(size: size),
      );
    }
    if (agent.state == AgentState.working) return ZorgSpinner(size: size);
    return Icon(
      switch (agent) {
        Agent(isWaiting: true) => LucideIcons.circleHelp,
        Agent(isFailed: true) => LucideIcons.circleAlert,
        Agent(isFinishedUnread: true) => LucideIcons.circleCheck,
        Agent(isAsleep: true) => LucideIcons.moon,
        _ => LucideIcons.circle,
      },
      size: size,
      color: color,
    );
  }
}

class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.icon, this.title, {super.key});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Catppuccin.of(context).indigo),
        const SizedBox(width: 10),
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class UnreachableBanner extends StatelessWidget {
  const UnreachableBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    if (session.connected) return const SizedBox.shrink();
    final since = session.unreachableSince;
    final colors = Catppuccin.of(context);
    final message = since == null
        ? 'Connecting to Zorg…'
        : 'Zorg unreachable since ${TimeOfDay.fromDateTime(since).format(context)}';
    return Container(
      width: double.infinity,
      color: colors.surface0,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(LucideIcons.cloudOff, size: 18, color: colors.yellow),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

Future<bool> confirmClose(
  BuildContext context, {
  required String name,
  required String detail,
}) =>
    confirm(context, title: 'Close “$name”?', detail: detail, action: 'Close');

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String detail,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<String?> askName(
  BuildContext context, {
  required String title,
  required String action,
  String label = 'Name',
  String initial = '',
  bool plain = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      title: title,
      action: action,
      label: label,
      initial: initial,
      plain: plain,
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.action,
    required this.label,
    required this.initial,
    required this.plain,
  });

  final String title;
  final String action;
  final String label;
  final String initial;
  final bool plain;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _name,
        autofocus: true,
        minLines: 1,
        maxLines: 5,
        keyboardType: TextInputType.text,
        autocorrect: !widget.plain,
        textCapitalization: widget.plain
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

Future<bool> closeAgent(BuildContext context, Agent agent) async {
  if (agent.isBusy) {
    final detail = agent.state == AgentState.working
        ? 'This agent is working. Closing it ends its session.'
        : 'This agent is waiting for you. Closing it ends its session.';
    if (!await confirmClose(context, name: agent.label, detail: detail)) {
      return false;
    }
  }
  if (!context.mounted) return false;
  ZorgScope.of(context).closeAgent(agent.id);
  return true;
}

class MoreMenu extends StatelessWidget {
  const MoreMenu({super.key, required this.actions});

  final Map<String, SheetAction> actions;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    return PopupMenuButton<String>(
      tooltip: 'More',
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 48),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
      ),
      icon: const Icon(LucideIcons.ellipsisVertical),
      onSelected: (label) => actions[label]!.run(),
      itemBuilder: (context) => [
        for (final MapEntry(key: label, value: action) in actions.entries)
          PopupMenuItem(
            value: label,
            child: Row(
              children: [
                Icon(action.icon, size: 18, color: colors.overlay1),
                const SizedBox(width: 12),
                Text(label),
              ],
            ),
          ),
      ],
    );
  }
}

typedef SheetAction = ({IconData icon, VoidCallback run});

void showActions(
  BuildContext context, {
  required String title,
  required Map<String, SheetAction> actions,
}) {
  final colors = Catppuccin.of(context);
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
          ),
          for (final MapEntry(key: label, value: action) in actions.entries)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(action.icon, color: colors.overlay1),
              title: Text(label),
              onTap: () {
                Navigator.of(sheet).pop();
                action.run();
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

InputDecoration composerDecoration(
  BuildContext context, {
  required String hint,
}) {
  final colors = Catppuccin.of(context);
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: colors.base,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: border,
  );
}
