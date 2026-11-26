import 'package:flutter/material.dart';

/// Configuración de temas institucional para la Plataforma de Auditoría de Sistemas
/// Municipalidad Distrital de Nueva Cajamarca (MDNC).
/// 
/// Incluye paleta estricta institucional y tipografía optimizada con aumento de +2 a +4 puntos
/// para alta legibilidad y accesibilidad visual.
class AppTheme {
  // Paleta Estricta - Tema Claro
  static const Color lightPrimary = Color(0xFF8BC34A);   // Verde institucional #8BC34A
  static const Color lightBackground = Color(0xFFF5F5F5);// Fondo #F5F5F5
  static const Color lightSurface = Color(0xFFFFFFFF);   // Superficies #FFFFFF
  static const Color lightText = Color(0xFF212121);      // Texto #212121
  static const Color lightTextSecondary = Color(0xFF616161);
  static const Color lightOutline = Color(0xFFBDBDBD);

  // Paleta Estricta - Tema Oscuro
  static const Color darkPrimary = Color(0xFFAED581);    // Verde claro institucional #AED581
  static const Color darkBackground = Color(0xFF121212); // Fondo #121212
  static const Color darkSurface = Color(0xFF1E1E1E);    // Superficies #1E1E1E
  static const Color darkText = Color(0xFFE0E0E0);       // Texto #E0E0E0
  static const Color darkTextSecondary = Color(0xFF9E9E9E);
  static const Color darkOutline = Color(0xFF424242);

  /// Construye un TextTheme con incremento de +2 a +4 puntos en toda la escala tipográfica
  /// para garantizar máxima accesibilidad y lectura confortable en usuarios mayores.
  static TextTheme _buildAccessibleTextTheme({required Color textColor, required Color secondaryTextColor}) {
    return TextTheme(
      // Títulos gigantes y encabezados (+3 a +4 pt)
      displayLarge: TextStyle(fontSize: 60, fontWeight: FontWeight.bold, color: textColor),
      displayMedium: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: textColor),
      displaySmall: TextStyle(fontSize: 39, fontWeight: FontWeight.bold, color: textColor),

      headlineLarge: TextStyle(fontSize: 35, fontWeight: FontWeight.bold, color: textColor, letterSpacing: -0.5),
      headlineMedium: TextStyle(fontSize: 31, fontWeight: FontWeight.w700, color: textColor),
      headlineSmall: TextStyle(fontSize: 27, fontWeight: FontWeight.w600, color: textColor),

      // Títulos de secciones y diálogos (+3 pt)
      titleLarge: TextStyle(fontSize: 25, fontWeight: FontWeight.w600, color: textColor),
      titleMedium: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: textColor),
      titleSmall: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: textColor),

      // Cuerpo de texto principal (+3 pt: de 16->19, de 14->17, de 12->15)
      bodyLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.normal, color: textColor, height: 1.5),
      bodyMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.normal, color: textColor, height: 1.45),
      bodySmall: TextStyle(fontSize: 15, fontWeight: FontWeight.normal, color: secondaryTextColor, height: 1.4),

      // Etiquetas, botones y campos (+3 pt: de 14->17, de 12->15, de 11->14)
      labelLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: textColor, letterSpacing: 0.5),
      labelMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: secondaryTextColor),
      labelSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: secondaryTextColor),
    );
  }

  /// Tema Claro Institucional
  static ThemeData get lightTheme {
    final colorScheme = const ColorScheme.light(
      primary: lightPrimary,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFDCEDC8),
      onPrimaryContainer: Color(0xFF2E5100),
      secondary: Color(0xFF689F38),
      onSecondary: Colors.white,
      surface: lightSurface,
      onSurface: lightText,
      surfaceContainerHighest: Color(0xFFEEEEEE),
      outline: lightOutline,
      error: Color(0xFFD32F2F),
      onError: Colors.white,
    );

    final textTheme = _buildAccessibleTextTheme(
      textColor: lightText,
      secondaryTextColor: lightTextSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: lightBackground,
      textTheme: textTheme,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: lightSurface,
        foregroundColor: lightText,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: lightText),
      ),
      cardTheme: CardThemeData(
        color: lightSurface,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE0E0E0), width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        labelStyle: const TextStyle(color: lightTextSecondary, fontSize: 17),
        hintStyle: const TextStyle(color: Color(0xFF9E9E9E), fontSize: 17),
        prefixIconColor: lightTextSecondary,
        suffixIconColor: lightTextSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightOutline, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightOutline, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightPrimary, width: 2.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD32F2F), width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD32F2F), width: 2.5),
        ),
        errorStyle: const TextStyle(fontSize: 14, color: Color(0xFFD32F2F)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: lightPrimary,
          foregroundColor: Colors.white,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE0E0E0),
        thickness: 1,
        space: 24,
      ),
    );
  }

  /// Tema Oscuro Institucional
  static ThemeData get darkTheme {
    final colorScheme = const ColorScheme.dark(
      primary: darkPrimary,
      onPrimary: Color(0xFF1B3600),
      primaryContainer: Color(0xFF33691E),
      onPrimaryContainer: Color(0xFFDCEDC8),
      secondary: lightPrimary,
      onSecondary: Colors.black,
      surface: darkSurface,
      onSurface: darkText,
      surfaceContainerHighest: Color(0xFF2C2C2C),
      outline: darkOutline,
      error: Color(0xFFEF5350),
      onError: Colors.black,
    );

    final textTheme = _buildAccessibleTextTheme(
      textColor: darkText,
      secondaryTextColor: darkTextSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: darkBackground,
      textTheme: textTheme,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: darkSurface,
        foregroundColor: darkText,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: darkText),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF2C2C2C), width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        labelStyle: const TextStyle(color: darkTextSecondary, fontSize: 17),
        hintStyle: const TextStyle(color: Color(0xFF757575), fontSize: 17),
        prefixIconColor: darkTextSecondary,
        suffixIconColor: darkTextSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkOutline, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkOutline, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkPrimary, width: 2.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFEF5350), width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFEF5350), width: 2.5),
        ),
        errorStyle: const TextStyle(fontSize: 14, color: Color(0xFFEF5350)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: darkPrimary,
          foregroundColor: const Color(0xFF1B3600),
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF2C2C2C),
        thickness: 1,
        space: 24,
      ),
    );
  }
}
