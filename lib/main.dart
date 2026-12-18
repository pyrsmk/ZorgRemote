import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'agent_screen.dart';
import 'connection.dart';
import 'files.dart';
import 'notifications.dart';
import 'push.dart';
import 'screens.dart';
import 'session.dart';
import 'share_screen.dart';
import 'theme.dart';

Future<void> main() async {
  LucideIcons.forceCompileTimeTreeShaking();
  WidgetsFlutterBinding.ensureInitialized();
  final notifier = LocalNotifier();
  final session = ZorgSession(
    connect: WebSocketConnection.connect,
    pairing: await loadPairing(),
    openWorkspaces: await loadOpenWorkspaces(),
    agentCommand: await loadAgentCommand(),
    push: await FirebasePush.start(notifier),
  );
  runApp(
    ZorgRemoteApp(
      session: session,
      notifier: notifier,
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
  late final StreamSubscription<List<LocalFile>> _shared;
  String? _agentToOpen;

  @override
  void initState() {
    super.initState();
    _notifications = AgentNotifications(widget.session, widget.notifier);
    _errors = widget.session.errors.listen(_showError);
    widget.session.addListener(_openWhenSynced);
    widget.notifier.start(_openAgent);
    _shared = widget.files.platform.shared.listen(_share);
  }

  @override
  void dispose() {
    widget.session.removeListener(_openWhenSynced);
    _errors.cancel();
    _shared.cancel();
    _notifications.dispose();
    super.dispose();
  }

  void _showError(String error) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  void _openAgent(String agentId) {
    final session = widget.session;
    final navigator = _navigator.currentState;
    if (navigator == null || session.agent(agentId) == null) {
      _agentToOpen = agentId;
      if (!session.syncing) session.startSync();
      return;
    }
    _agentToOpen = null;
    navigator.popUntil((route) => route.isFirst);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => AgentScreen(agentId: agentId)),
    );
  }

  void _share(List<LocalFile> files) {
    if (!widget.session.syncing) widget.session.startSync();
    _navigator.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => ShareScreen(files: files)),
    );
  }

  void _openWhenSynced() {
    final agentId = _agentToOpen;
    if (agentId == null) return;
    if (!widget.session.syncing) {
      _agentToOpen = null;
    } else if (widget.session.agent(agentId) != null) {
      _openAgent(agentId);
    }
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
