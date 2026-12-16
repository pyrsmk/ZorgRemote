import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'agent_screen.dart';
import 'connection.dart';
import 'files.dart';
import 'notifications.dart';
import 'screens.dart';
import 'session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = ZorgSession(
    connect: WebSocketConnection.connect,
    pairing: await loadPairing(),
    openWorkspaces: await loadOpenWorkspaces(),
    agentCommand: await loadAgentCommand(),
  );
  runApp(
    ZorgRemoteApp(
      session: session,
      notifier: LocalNotifier(),
      files: await RemoteFiles.create(session),
    ),
  );
}

class ZorgRemoteApp extends StatefulWidget {
  const ZorgRemoteApp({
    super.key,
    required this.session,
    required this.notifier,
    required this.files,
  });

  final ZorgSession session;
  final Notifier notifier;
  final RemoteFiles files;

  @override
  State<ZorgRemoteApp> createState() => _ZorgRemoteAppState();
}

class _ZorgRemoteAppState extends State<ZorgRemoteApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final AgentNotifications _notifications;
  late final StreamSubscription<String> _errors;

  @override
  void initState() {
    super.initState();
    _notifications = AgentNotifications(widget.session, widget.notifier);
    _errors = widget.session.errors.listen(_showError);
    widget.notifier.start(_openAgent);
  }

  @override
  void dispose() {
    _errors.cancel();
    _notifications.dispose();
    super.dispose();
  }

  void _showError(String error) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  void _openAgent(String agentId) {
    final navigator = _navigator.currentState;
    if (navigator == null || widget.session.agent(agentId) == null) return;
    navigator.popUntil((route) => route.isFirst);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => AgentScreen(agentId: agentId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ZorgScope(
      session: widget.session,
      child: FilesScope(
        files: widget.files,
        child: MaterialApp(
          title: 'Zorg Remote',
          navigatorKey: _navigator,
          scaffoldMessengerKey: _messenger,
          debugShowCheckedModeBanner: false,
          theme: Catppuccin.latte.themeData(Brightness.light),
          darkTheme: Catppuccin.mocha.themeData(Brightness.dark),
          home: const RootScreen(),
        ),
      ),
    );
  }
}
