import 'package:material_ui/material_ui.dart';

import 'model.dart';

@immutable
class Catppuccin extends ThemeExtension<Catppuccin> {
  const Catppuccin({
    required this.base,
    required this.mantle,
    required this.crust,
    required this.surface0,
    required this.surface1,
    required this.overlay0,
    required this.subtext0,
    required this.text,
    required this.blue,
    required this.green,
    required this.peach,
    required this.red,
    required this.mauve,
  });

  static const latte = Catppuccin(
    base: Color(0xffeff1f5),
    mantle: Color(0xffe6e9ef),
    crust: Color(0xffdce0e8),
    surface0: Color(0xffccd0da),
    surface1: Color(0xffbcc0cc),
    overlay0: Color(0xff9ca0b0),
    subtext0: Color(0xff6c6f85),
    text: Color(0xff4c4f69),
    blue: Color(0xff1e66f5),
    green: Color(0xff40a02b),
    peach: Color(0xfffe640b),
    red: Color(0xffd20f39),
    mauve: Color(0xff8839ef),
  );

  static const mocha = Catppuccin(
    base: Color(0xff1e1e2e),
    mantle: Color(0xff181825),
    crust: Color(0xff11111b),
    surface0: Color(0xff313244),
    surface1: Color(0xff45475a),
    overlay0: Color(0xff6c7086),
    subtext0: Color(0xffa6adc8),
    text: Color(0xffcdd6f4),
    blue: Color(0xff89b4fa),
    green: Color(0xffa6e3a1),
    peach: Color(0xfffab387),
    red: Color(0xfff38ba8),
    mauve: Color(0xffcba6f7),
  );

  final Color base;
  final Color mantle;
  final Color crust;
  final Color surface0;
  final Color surface1;
  final Color overlay0;
  final Color subtext0;
  final Color text;
  final Color blue;
  final Color green;
  final Color peach;
  final Color red;
  final Color mauve;

  static Catppuccin of(BuildContext context) =>
      Theme.of(context).extension<Catppuccin>()!;

  Color stateColor(Agent agent) {
    if (agent.isWaiting) return peach;
    if (agent.isFailed) return red;
    if (agent.isFinishedUnread) return green;
    if (agent.state == AgentState.working) return blue;
    if (agent.isAsleep) return surface1;
    return overlay0;
  }

  ThemeData themeData(Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: blue,
      onPrimary: base,
      primaryContainer: surface0,
      onPrimaryContainer: text,
      secondary: mauve,
      onSecondary: base,
      secondaryContainer: surface0,
      onSecondaryContainer: text,
      error: red,
      onError: base,
      surface: base,
      onSurface: text,
      onSurfaceVariant: subtext0,
      surfaceContainerLowest: crust,
      surfaceContainerLow: mantle,
      surfaceContainer: mantle,
      surfaceContainerHigh: surface0,
      surfaceContainerHighest: surface1,
      outline: overlay0,
      outlineVariant: surface0,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: base,
      extensions: [this],
      appBarTheme: AppBarTheme(
        backgroundColor: base,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 60,
        backgroundColor: mantle,
        indicatorColor: surface0,
      ),
      dividerTheme: DividerThemeData(color: surface0, space: 1),
      popupMenuTheme: PopupMenuThemeData(color: surface0),
      dialogTheme: DialogThemeData(backgroundColor: mantle),
    );
  }

  @override
  Catppuccin copyWith() => this;

  @override
  Catppuccin lerp(Catppuccin? other, double t) =>
      t < 0.5 ? this : other ?? this;
}
