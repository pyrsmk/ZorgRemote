import 'package:material_ui/material_ui.dart';

import 'demo.dart';
import 'screens.dart';
import 'session.dart';
import 'theme.dart';

void main() {
  runApp(ZorgRemoteApp(session: demoSession()));
}

class ZorgRemoteApp extends StatelessWidget {
  const ZorgRemoteApp({super.key, required this.session});

  final ZorgSession session;

  @override
  Widget build(BuildContext context) {
    return ZorgScope(
      session: session,
      child: MaterialApp(
        title: 'Zorg Remote',
        debugShowCheckedModeBanner: false,
        theme: Catppuccin.latte.themeData(Brightness.light),
        darkTheme: Catppuccin.mocha.themeData(Brightness.dark),
        home: const RootScreen(),
      ),
    );
  }
}
