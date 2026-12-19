import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'theme.dart';

void showEffort(BuildContext context, String agentId) {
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
    final content = Material(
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
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              secondary: Icon(LucideIcons.rainbow, color: colors.overlay1),
              title: const Text('Ultracode'),
              value: agent.ultracode,
              onChanged: (on) => session.setUltracode(agent.id, on),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: agent.ultracode
                ? const RepaintBoundary(child: Rainbow())
                : const SizedBox.expand(),
          ),
        ),
        RepaintBoundary(child: content),
      ],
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

class Rainbow extends StatefulWidget {
  const Rainbow({super.key});

  @override
  State<Rainbow> createState() => _RainbowState();
}

class _RainbowState extends State<Rainbow> with SingleTickerProviderStateMixin {
  late final _shift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _shift.stop();
    } else if (!_shift.isAnimating) {
      _shift.repeat();
    }
  }

  @override
  void dispose() {
    _shift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tints = [
      for (final hue in const [0.0, 30, 55, 130, 200, 265, 320, 360])
        HSVColor.fromAHSV(
          1,
          hue.toDouble(),
          dark ? 0.85 : 0.6,
          dark ? 0.6 : 1,
        ).toColor(),
    ];
    return AnimatedBuilder(
      animation: _shift,
      builder: (context, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tints,
            tileMode: TileMode.repeated,
            transform: _Slide(_shift.value),
          ),
        ),
      ),
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.shift);

  final double shift;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * shift, bounds.height * shift, 0);
}
