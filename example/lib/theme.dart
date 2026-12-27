import 'package:material_ui/material_ui.dart';

/// The app's light or dark theme.
ThemeData notesTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final ColorScheme scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF0B5D4E),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFF86D9C3) : const Color(0xFF0B5D4E),
        onPrimary: dark ? const Color(0xFF04372D) : Colors.white,
        primaryContainer: dark
            ? const Color(0xFF1D5447)
            : const Color(0xFFCBE7DF),
        onPrimaryContainer: dark
            ? const Color(0xFFD0F1E7)
            : const Color(0xFF06382F),
        surface: dark ? const Color(0xFF11211D) : const Color(0xFFEFF4F2),
        onSurface: dark ? const Color(0xFFE0EBE7) : const Color(0xFF10231F),
        onSurfaceVariant: dark
            ? const Color(0xFFA6BCB5)
            : const Color(0xFF4B625C),
        surfaceContainerLow: dark ? const Color(0xFF192C27) : Colors.white,
        outlineVariant: dark
            ? const Color(0xFF33493F)
            : const Color(0xFFCBD8D4),
      );
  final ThemeData base = ThemeData(colorScheme: scheme);
  const RoundedRectangleBorder control = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  OutlineInputBorder field(Color color, double width) => OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide(color: color, width: width),
  );
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: base.textTheme.copyWith(
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: control),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: control,
        minimumSize: const Size(48, 44),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      enabledBorder: field(scheme.outlineVariant, 1),
      focusedBorder: field(scheme.primary, 2),
    ),
  );
}
