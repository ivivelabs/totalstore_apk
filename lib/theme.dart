import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// KenaBecha colours, taken from kenabecha.store: ink buttons, brand yellow
/// highlights and warm off-white surfaces.
class C {
  /// Ink: buttons, headings, selected states.
  static const primary = Color(0xFF191712);

  /// Brand yellow. A fill colour only (with ink on it); too light for text.
  static const brand = Color(0xFFFFCC19);

  /// Pale yellow wash for highlighted cards and banners.
  static const tint = Color(0xFFFFF2C2);

  /// Accent for text and icons on light backgrounds: a deep amber that reads
  /// like the brand yellow but passes contrast.
  static const secondary = Color(0xFF8A6100);
  static const tertiary = Color(0xFFB45309);
  static const neutral = Color(0xFF8A867D);
  static const bg = Color(0xFFF5F4F0);
  static const card = Colors.white;
  static const line = Color(0xFFE7E5DF);
  static const chip = Color(0xFFEFEDE7);
  static const text = Color(0xFF191712);
  static const sub = Color(0xFF54524F);
  static const red = Color(0xFFD32F2F);
  static const orange = Color(0xFFF59E0B);
  static const green = Color(0xFF16A34A);
  static const purple = Color(0xFF8B5CF6);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: C.brand,
    primary: C.primary,
    onPrimary: Colors.white,
    secondary: C.brand,
    onSecondary: C.primary,
    surface: C.bg,
    onSurface: C.text,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: C.bg);
  // Geist for text, Outfit for big headings, as on kenabecha.store.
  final body = GoogleFonts.geistTextTheme(base.textTheme).apply(bodyColor: C.text, displayColor: C.text);
  final text = body.copyWith(
    displayLarge: GoogleFonts.outfit(textStyle: body.displayLarge),
    displayMedium: GoogleFonts.outfit(textStyle: body.displayMedium),
    displaySmall: GoogleFonts.outfit(textStyle: body.displaySmall),
    headlineLarge: GoogleFonts.outfit(textStyle: body.headlineLarge),
    headlineMedium: GoogleFonts.outfit(textStyle: body.headlineMedium),
    headlineSmall: GoogleFonts.outfit(textStyle: body.headlineSmall),
  );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: C.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: C.text,
      titleTextStyle: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w700, color: C.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: C.primary, foregroundColor: Colors.white, shape: rounded),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(backgroundColor: C.primary, foregroundColor: Colors.white, shape: rounded, elevation: 0),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: C.text, side: const BorderSide(color: C.line), shape: rounded),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.secondary)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: C.brand, foregroundColor: C.primary),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.primary),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.primary : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.brand : null),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.primary : null),
    ),
    inputDecorationTheme: InputDecorationTheme(
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.primary, width: 1.5)),
    ),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: C.primary, selectionColor: C.tint, selectionHandleColor: C.primary),
    dividerColor: C.line,
  );
}

TextStyle mono([double size = 12, Color? color, FontWeight? w]) =>
    GoogleFonts.geistMono(fontSize: size, color: color ?? C.text, fontWeight: w);

const taka = '৳';

/// Outfit, the kenabecha.store display face: page titles, big numbers and section headings.
class Txt {
  static TextStyle title([Color color = C.text]) => GoogleFonts.outfit(fontSize: 30, fontWeight: FontWeight.w700, color: color, height: 1.1);
  static TextStyle heading([double size = 17, Color color = C.text]) => GoogleFonts.outfit(fontSize: size, fontWeight: FontWeight.w700, color: color);
  static TextStyle figure([double size = 26, Color color = C.text]) => GoogleFonts.outfit(fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1.1);
}

/// The KenaBecha logo (yellow square, ink bag).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset('assets/brand/logo.png', width: size, height: size, semanticLabel: 'KenaBecha'),
      );
}

/// The store's own logo, like the web dashboard, or the KenaBecha mark when it hasn't uploaded one.
class StoreMark extends StatelessWidget {
  const StoreMark({super.key, this.url, this.size = 26});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = BrandMark(size: size);
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Container(
        color: Colors.white,
        width: size,
        height: size,
        child: Image.network(
          url!,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback,
          loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
        ),
      ),
    );
  }
}
