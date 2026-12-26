import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'worlds.dart';

/// Module accents, tuned to stay readable on both themes.
abstract final class AppColors {
  static const brand = Color(0xFF0B5CC4);
  static const deepEmerald = Color(0xFF0B4A3C);
  static const gold = Color(0xFFC79A3B);
  static const ivory = Color(0xFFFAF7F0);
  static const night = Color(0xFF0D1412);
  static const income = Color(0xFF2E9E6B);
  static const expense = Color(0xFFD0563F);
  static const water = Color(0xFF3A8FD0);
  static const plum = Color(0xFF8A5BA8);
  static const rose = Color(0xFFC75C78);
  static const slate = Color(0xFF4F6F92);

  /// Fixed order for category charts.
  static const series = [brand, gold, water, expense, plum, rose, slate, Color(0xFF7A8B3C), Color(0xFFB0713A), Color(0xFF5AA7A0)];
}

final _themes = <World, ThemeData>{};

/// The look of one category.
ThemeData buildTheme([World world = World.home]) => _themes[world] ??= _build(world);

/// Dresses everything below it, dialogs and sheets included, in a category's look.
class WorldTheme extends StatelessWidget {
  const WorldTheme({super.key, required this.world, required this.child});
  final World world;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(data: buildTheme(world), child: child);
}

ThemeData _build(World world) {
  final style = WorldStyle.create(world);
  const onPrimary = Colors.white;
  final surface = style.surface;
  const navy = Color(0xFF12213F);
  final primary = style.primary;
  // Solid stand-ins for the glass, used by sheets, menus and fields.
  Color mix(double t) => Color.alphaBlend(primary.withValues(alpha: t), surface);
  final scheme = ColorScheme.fromSeed(seedColor: primary, brightness: Brightness.light).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    secondary: const Color(0xFF8F6A1B),
    surface: surface,
    onSurface: navy,
    onSurfaceVariant: const Color(0xFF414D66),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: mix(0.06),
    surfaceContainerHigh: mix(0.10),
    surfaceContainerHighest: mix(0.14),
    outlineVariant: mix(0.15),
  );
  final radius = BorderRadius.circular(14);
  final base = ThemeData(colorScheme: scheme, fontFamily: 'GoogleSansFlex', scaffoldBackgroundColor: scheme.surface);
  final text = base.textTheme;
  TextStyle? big(TextStyle? s) => s?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w700, letterSpacing: 0, fontVariations: const [FontVariation('wght', 700), FontVariation('ROND', 100)]);
  TextStyle? w(TextStyle? s, FontWeight weight, [double spacing = 0]) => s?.copyWith(fontWeight: weight, letterSpacing: spacing, color: scheme.onSurface);
  return base.copyWith(
    extensions: [style],
    textTheme: text.copyWith(
      displaySmall: big(text.displaySmall),
      headlineMedium: big(text.headlineMedium),
      headlineSmall: big(text.headlineSmall),
      titleLarge: w(text.titleLarge, FontWeight.w700),
      titleMedium: w(text.titleMedium, FontWeight.w600),
      titleSmall: w(text.titleSmall, FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      // A see-through bar would otherwise be taken for a dark one.
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: big(text.titleLarge)?.copyWith(fontFamily: 'GoogleSansFlex', fontSize: 24),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.error),
      ),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.5)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: Colors.white,
      selectedColor: scheme.primary,
      labelStyle: TextStyle(
        fontFamily: 'GoogleSansFlex',
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.onPrimary : scheme.onSurface),
      ),
      iconTheme: IconThemeData(color: scheme.primary),
      showCheckmark: false,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary, shape: const StadiumBorder(), elevation: 3),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: const StadiumBorder()),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(16)),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: ShapeDecoration(shape: const StadiumBorder(), color: scheme.primary),
      labelColor: scheme.onPrimary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      splashBorderRadius: BorderRadius.circular(30),
      labelStyle: const TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 15),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
  );
}
