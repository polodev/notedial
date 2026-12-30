import 'package:material_ui/material_ui.dart';

ThemeData appTheme(Brightness b) {
  final light = b == Brightness.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF25D366),
    brightness: b,
    // The generated greens are dull. These stay readable on the backgrounds.
    primary: light ? const Color(0xFF15803D) : const Color(0xFF25D366),
    onPrimary: light ? Colors.white : const Color(0xFF00391A),
    secondaryContainer: light ? const Color(0xFFCFF5D6) : const Color(0xFF14532D),
    onSecondaryContainer: light ? const Color(0xFF0B3D1E) : const Color(0xFFD1F7DA),
  );
  final back = light ? scheme.surfaceContainer : scheme.surface;
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: back,
    appBarTheme: AppBarTheme(backgroundColor: back),
  );
}
