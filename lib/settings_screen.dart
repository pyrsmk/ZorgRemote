import 'package:material_ui/material_ui.dart';

import 'pairing_screen.dart';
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
      appBar: AppBar(title: const Text('Settings')),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: ListView(
              children: [
                const _Section('Agents'),
                ListTile(
                  leading: Icon(Icons.terminal, color: colors.overlay0),
                  title: const Text('Agent command'),
                  subtitle: Text(
                    session.agentCommand,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  onTap: () => _editAgentCommand(context),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Typed in a new terminal of Zorg to start an agent.',
                    style: TextStyle(fontSize: 12, color: colors.subtext0),
                  ),
                ),
                const _Section('Zorg'),
                ListTile(
                  leading: Icon(Icons.sync_disabled, color: colors.overlay0),
                  title: const Text('Stop syncing'),
                  subtitle: Text(
                    'Disconnect from Zorg and keep the pairing.',
                    style: TextStyle(color: colors.subtext0),
                  ),
                  onTap: session.stopSync,
                ),
                ListTile(
                  leading: Icon(Icons.qr_code_scanner, color: colors.overlay0),
                  title: const Text('Pair again'),
                  subtitle: Text(
                    'Scan a new QR code of Zorg.',
                    style: TextStyle(color: colors.subtext0),
                  ),
                  onTap: () => scanPairing(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: Catppuccin.of(context).blue),
      ),
    );
  }
}
