import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'theme.dart';

void showEffort(BuildContext context, String agentId) {
  if (!ZorgScope.read(context).reachable) return;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: false,
    clipBehavior: Clip.antiAlias,
    builder: (_) => EffortSheet(agentId: agentId),
  );
}

class EffortSheet extends StatelessWidget {
  const EffortSheet({super.key, required this.agentId});

  final String agentId;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final agent = session.agent(agentId);
    if (agent == null) return const SizedBox.shrink();
    final colors = Catppuccin.of(context);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 48,
              child: Center(
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.surface1,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Effort',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final level in effortLevels)
              _LevelTile(
                level: level,
                current: level == agent.effort,
                onTap: () {
                  Navigator.of(context).pop();
                  session.setEffort(agent.id, level);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.level,
    required this.current,
    required this.onTap,
  });

  final String level;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      selected: current,
      selectedColor: colors.blue,
      leading: Icon(
        current ? LucideIcons.circleCheck : LucideIcons.circle,
        color: current ? colors.blue : colors.overlay1,
      ),
      title: Text(
        level,
        style: current ? const TextStyle(fontWeight: FontWeight.w600) : null,
      ),
      onTap: onTap,
    );
  }
}
