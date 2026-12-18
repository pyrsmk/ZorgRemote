import 'package:material_ui/material_ui.dart';

import 'agent_list.dart';
import 'agent_screen.dart';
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
      appBar: AppBar(title: const Text('Send to an agent')),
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
                        file.isImage
                            ? Icons.image_outlined
                            : Icons.insert_drive_file_outlined,
                        size: 18,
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
              showWorkspace: true,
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
