import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'agent_list.dart';
import 'agent_screen.dart';
import 'calls_view.dart';
import 'files.dart';
import 'session.dart';
import 'widgets.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.files});

  final List<LocalFile> files;

  @override
  Widget build(BuildContext context) {
    final session = ZorgScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Send to an agent'),
        actions: const [CallsIndicator()],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final file in files)
                    Chip(
                      avatar: Icon(
                        file.isImage ? LucideIcons.image : LucideIcons.file,
                        size: 16,
                      ),
                      label: Text(file.name),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: AgentList(
              agents: session.agents,
              onOpen: (agent) => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      AgentScreen(agentId: agent.id, attachments: files),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
