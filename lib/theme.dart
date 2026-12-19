import 'package:material_ui/material_ui.dart';

import 'model.dart';

const monospace = 'JetBrains Mono';

@immutable
class Catppuccin extends ThemeExtension<Catppuccin> {
  const Catppuccin({
    required this.base,
    required this.mantle,
    required this.crust,
    required this.surface0,
    required this.surface1,
    required this.overlay0,
    required this.overlay1,
    required this.subtext0,
    required this.text,
    required this.blue,
    required this.green,
    required this.yellow,
    required this.peach,
    required this.red,
    required this.mauve,
    required this.lavender,
    required this.indigo,
    required this.glow,
  });

  static const latte = Catppuccin(
    base: Color(0xffeff1f5),
    mantle: Color(0xffe6e9ef),
    crust: Color(0xffdce0e8),
    surface0: Color(0xffccd0da),
    surface1: Color(0xffbcc0cc),
    overlay0: Color(0xff9ca0b0),
    overlay1: Color(0xff8c8fa1),
    subtext0: Color(0xff6c6f85),
    text: Color(0xff4c4f69),
    blue: Color(0xff1e66f5),
    green: Color(0xff40a02b),
    yellow: Color(0xffdf8e1d),
    peach: Color(0xfffe640b),
    red: Color(0xffd20f39),
    mauve: Color(0xff8839ef),
    lavender: Color(0xff7287fd),
    indigo: Color(0xff4b5cff),
    glow: Color(0xff4b5cff),
  );

  static const mocha = Catppuccin(
    base: Color(0xff1e1e2e),
    mantle: Color(0xff181825),
    crust: Color(0xff11111b),
    surface0: Color(0xff313244),
    surface1: Color(0xff45475a),
    overlay0: Color(0xff6c7086),
    overlay1: Color(0xff7f849c),
    subtext0: Color(0xffa6adc8),
    text: Color(0xffcdd6f4),
    blue: Color(0xff89b4fa),
    green: Color(0xffa6e3a1),
    yellow: Color(0xfff9e2af),
    peach: Color(0xfffab387),
    red: Color(0xfff38ba8),
    mauve: Color(0xffcba6f7),
    lavender: Color(0xffb4befe),
    indigo: Color(0xff8197ff),
    glow: Color(0xff4b5cff),
  );

  final Color base;
  final Color mantle;
  final Color crust;
  final Color surface0;
  final Color surface1;
  final Color overlay0;
  final Color overlay1;
  final Color subtext0;
  final Color text;
  final Color blue;
  final Color green;
  final Color yellow;
  final Color peach;
  final Color red;
  final Color mauve;
  final Color lavender;
  final Color indigo;
  final Color glow;

  static Catppuccin of(BuildContext context) =>
      Theme.of(context).extension<Catppuccin>()!;

  Color stateColor(Agent agent) {
    if (agent.isWaiting) return yellow;
    if (agent.isFailed) return red;
    if (agent.isFinishedUnread) return green;
    if (agent.state == AgentState.working) return indigo;
    return overlay0;
  }

  TextStyle get sectionStyle => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
    color: subtext0,
  );

  ThemeData themeData(Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: indigo,
      onPrimary: crust,
      primaryContainer: surface0,
      onPrimaryContainer: text,
      secondary: lavender,
      onSecondary: crust,
      secondaryContainer: surface0,
      onSecondaryContainer: text,
      error: red,
      onError: crust,
      surface: base,
      onSurface: text,
      onSurfaceVariant: subtext0,
      surfaceContainerLowest: crust,
      surfaceContainerLow: mantle,
      surfaceContainer: mantle,
      surfaceContainerHigh: mantle,
      surfaceContainerHighest: surface0,
      outline: surface1,
      outlineVariant: surface0,
    );
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final typography = Typography.material2021();
    final type = brightness == Brightness.dark
        ? typography.white
        : typography.black;
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: surface1),
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: base,
      extensions: [this],
      iconTheme: IconThemeData(color: text, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: mantle,
        foregroundColor: text,
        scrolledUnderElevation: 0,
        toolbarHeight: 56,
        titleSpacing: 16,
        shape: Border(bottom: BorderSide(color: surface0)),
        titleTextStyle: type.titleLarge!.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        iconTheme: IconThemeData(color: text, size: 22),
        actionsIconTheme: IconThemeData(color: text, size: 22),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 60,
        backgroundColor: mantle,
        indicatorColor: surface0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => type.labelMedium!.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: states.contains(WidgetState.selected) ? text : overlay1,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? indigo : overlay1,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: overlay1,
        titleTextStyle: type.bodyLarge!.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        subtitleTextStyle: type.bodyMedium!.copyWith(
          fontSize: 13,
          color: subtext0,
        ),
      ),
      dividerTheme: DividerThemeData(color: surface0, space: 1, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: indigo,
          foregroundColor: crust,
          shape: rounded,
          minimumSize: const Size(0, 44),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: surface1),
          shape: rounded,
          minimumSize: const Size(0, 44),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: indigo, shape: rounded),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          disabledForegroundColor: overlay0,
          disabledBackgroundColor: surface0,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: field,
        enabledBorder: field,
        disabledBorder: field.copyWith(borderSide: BorderSide(color: surface0)),
        focusedBorder: field.copyWith(borderSide: BorderSide(color: lavender)),
        hintStyle: TextStyle(color: overlay0),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: overlay0, width: 1.5),
        checkColor: WidgetStatePropertyAll(crust),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface0,
        side: BorderSide.none,
        shape: rounded,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: mantle,
        dragHandleColor: surface1,
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: mantle,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: mantle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: surface0),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surface0,
        contentTextStyle: type.bodyMedium!.copyWith(color: text),
        shape: rounded,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: indigo,
        linearTrackColor: surface0,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: indigo,
        selectionColor: indigo.withValues(alpha: 0.3),
        selectionHandleColor: indigo,
      ),
    );
  }

  @override
  Catppuccin copyWith() => this;

  @override
  Catppuccin lerp(Catppuccin? other, double t) =>
      t < 0.5 ? this : other ?? this;
}
