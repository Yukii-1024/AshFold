import 'package:material_ui/material_ui.dart';

ThemeData buildAshfoldTheme() {
  const primary = Color(0xff2c564d);
  const primaryContainer = Color(0xffdce9e4);
  const surface = Color(0xfffcfdfb);
  const canvas = Color(0xfff4f5f3);
  const border = Color(0xffe2e6e3);

  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      primaryContainer: primaryContainer,
      surface: surface,
      surfaceContainerHighest: const Color(0xffedf0ee),
      outlineVariant: border,
    ),
    scaffoldBackgroundColor: canvas,
    dividerColor: border,
    dividerTheme: const DividerThemeData(color: border, thickness: 1, space: 1),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size.square(42),
        iconSize: 20,
        foregroundColor: const Color(0xff2c3532),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      elevation: 4,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: 420,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}
