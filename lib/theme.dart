import 'package:material_ui/material_ui.dart';

/// Paleta escura do JamPipe: fundo quase preto, laranja de destaque e texto claro.
abstract final class JamColors {
  static const background = Color(0xFF0B0D12);
  static const surface = Color(0xFF131722);
  static const surfaceHigh = Color(0xFF1C2230);
  static const border = Color(0xFF2A3242);
  static const primary = Color(0xFFFF7A3D);
  static const amber = Color(0xFFFFB020);
  static const onPrimary = Color(0xFF1D0D04);
  static const text = Color(0xFFF5F7FA);
  static const muted = Color(0xFF9AA4B2);
  static const danger = Color(0xFFFF5A5F);
  static const success = Color(0xFF3DDC97);
}

ThemeData buildJamTheme() {
  const scheme = ColorScheme.dark(
    primary: JamColors.primary,
    onPrimary: JamColors.onPrimary,
    secondary: JamColors.amber,
    onSecondary: Color(0xFF1D1300),
    surface: JamColors.surface,
    onSurface: JamColors.text,
    error: JamColors.danger,
    onError: Colors.white,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: JamColors.background,
    visualDensity: VisualDensity.standard,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: JamColors.text,
      displayColor: JamColors.text,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: JamColors.background,
      foregroundColor: JamColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: JamColors.primary,
    ),
    dividerTheme: const DividerThemeData(color: JamColors.border, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: JamColors.primary,
        foregroundColor: JamColors.onPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: JamColors.surfaceHigh,
      contentTextStyle: TextStyle(color: JamColors.text),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
