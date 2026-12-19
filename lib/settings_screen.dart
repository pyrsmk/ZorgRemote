import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    final colors = Catppuccin.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const ScreenTitle(LucideIcons.settings, 'Settings'),
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: ListView(
              children: [
                const _Section('Agents'),
                ListTile(
                  leading: const Icon(LucideIcons.squareTerminal),
                  title: const Text('Agent command'),
                  subtitle: Text(
                    session.agentCommand,
                    style: const TextStyle(fontFamily: monospace),
                  ),
                  onTap: () => _editAgentCommand(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(56, 0, 16, 0),
                  child: Text(
                    'Typed in a new terminal of Zorg to start an agent.',
                    style: TextStyle(fontSize: 12, color: colors.overlay1),
                  ),
                ),
                const _Section('Zorg'),
                ListTile(
                  leading: const Icon(LucideIcons.unlink),
                  title: const Text('Unpair'),
                  subtitle: const Text(
                    'Forget Zorg, to pair again from its QR code.',
                  ),
                  onTap: () => _unpair(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _unpair(BuildContext context) async {
    final session = ZorgScope.of(context);
    final confirmed = await confirm(
      context,
      title: 'Unpair from Zorg?',
      detail: 'Pairing again takes the QR code of “Pair Phone” in Zorg.',
      action: 'Unpair',
    );
    if (confirmed) session.unpair();
  }

  Future<void> _editAgentCommand(BuildContext context) async {
    final session = ZorgScope.of(context);
    final command = await askName(
      context,
      title: 'Agent command',
      action: 'Save',
      label: 'Command',
      initial: session.agentCommand,
      plain: true,
    );
    if (command != null) session.setAgentCommand(command);
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: Catppuccin.of(context).sectionStyle,
      ),
    );
  }
}
