import 'package:material_ui/material_ui.dart';

import 'agent_screen.dart';
import 'demo.dart';
import 'notifications.dart';
import 'screens.dart';
import 'session.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ZorgRemoteApp(session: demoSession(), notifier: LocalNotifier()));
}

class ZorgRemoteApp extends StatefulWidget {
  const ZorgRemoteApp({
    super.key,
    required this.session,
    required this.notifier,
  });

  final ZorgSession session;
  final Notifier notifier;

  @override
  State<ZorgRemoteApp> createState() => _ZorgRemoteAppState();
}

class _ZorgRemoteAppState extends State<ZorgRemoteApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final AgentNotifications _notifications;

  @override
  void initState() {
    super.initState();
    _notifications = AgentNotifications(widget.session, widget.notifier);
    widget.notifier.start(_openAgent);
  }

  @override
  void dispose() {
    _notifications.dispose();
    super.dispose();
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
      child: MaterialApp(
        title: 'Zorg Remote',
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        theme: Catppuccin.latte.themeData(Brightness.light),
        darkTheme: Catppuccin.mocha.themeData(Brightness.dark),
        home: const RootScreen(),
      ),
    );
  }
}
