import 'package:material_ui/material_ui.dart';

ThemeData appTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF3B6CB4), brightness: b);
  final back = b == Brightness.light ? scheme.surfaceContainer : scheme.surface;
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: back,
    appBarTheme: AppBarTheme(backgroundColor: back),
  );
}
