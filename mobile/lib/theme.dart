import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class CnsColors {
  static const background = Color(0xFF0D0E0C);
  static const bar = Color(0xFF070807);
  static const surface = Color(0xFF161814);
  static const surface2 = Color(0xFF20231D);
  static const border = Color(0xFF33372F);
  static const text = Color(0xFFEEF0E8);
  static const textMuted = Color(0xFFA6AB9F);
  static const faint = Color(0xFF858A7E);
  static const ink = Color(0xFF111111);
  static const green = Color(0xFF0E7A3C);
  static const accent = Color(0xFF57C97F);
  static const aqua = Color(0xFF6FD0C9);
  static const yellow = Color(0xFFF0C75E);
  static const red = Color(0xFFF2766B);
  static const danger = Color(0xFFB3261E);
  static const redBorder = Color(0xFF5A2A26);
  static const disc = Color(0xFF050605);
  static const groove = Color(0xFF1B1E19);
  static const tick = Color(0xFF2A2E26);
  static const noticeShadow = BoxShadow(color: Color(0x99000000), offset: Offset(0, 12), blurRadius: 30);
  static const scrim = Color(0x9E000000);
  static const portraits = [
    Color(0xFF2B3A2E),
    Color(0xFF4A2B3A),
    Color(0xFF3A2B2B),
    Color(0xFF2B3346),
    Color(0xFF2B3E3A),
    Color(0xFF46372B),
    Color(0xFF33334A),
  ];
  static const kinds = {
    'album': yellow,
    'ep': Color(0xFF7FB2F0),
    'single': Color(0xFFF08C5A),
    'featuring': Color(0xFFC9A0EB),
    'compile': textMuted,
  };
}

abstract final class CnsText {
  static const display = 'Bricolage Grotesque';
  static const welcome = TextStyle(fontFamily: display, fontSize: 42, fontWeight: FontWeight.w800, height: 1);
  static const page = TextStyle(
    fontFamily: display,
    fontSize: 38,
    fontWeight: FontWeight.w800,
    height: 1,
    letterSpacing: -0.5,
  );
  static const brand = TextStyle(fontFamily: display, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: 0.2);
  static const confirmation = TextStyle(fontFamily: display, fontSize: 34, fontWeight: FontWeight.w800, height: 1.05);
  static const dialog = TextStyle(fontFamily: display, fontSize: 24, fontWeight: FontWeight.w700, height: 1.1);
  static const state = TextStyle(fontFamily: display, fontSize: 22, fontWeight: FontWeight.w700, height: 1.1);
  static const toolbar = TextStyle(
    fontFamily: display,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: CnsColors.text,
    height: 1.1,
  );
  static const section = TextStyle(fontFamily: display, fontSize: 18, fontWeight: FontWeight.w700, height: 1.1);
  static const cardTitle = TextStyle(fontFamily: display, fontSize: 17, fontWeight: FontWeight.w700, height: 1.1);

  static const day = TextStyle(fontFamily: display, fontSize: 26, fontWeight: FontWeight.w800, height: 1);
  static const release = TextStyle(fontFamily: display, fontSize: 40, fontWeight: FontWeight.w800, height: 1);
  static const pick = TextStyle(fontFamily: display, fontSize: 32, fontWeight: FontWeight.w800, height: 1);
  static const heavyDialog = TextStyle(fontFamily: display, fontSize: 24, fontWeight: FontWeight.w800, height: 1.1);
  static const initials = TextStyle(fontFamily: display, fontWeight: FontWeight.w700, height: 1);
  static const artist = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
  static const choice = TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600);
  static const eyebrow = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    color: CnsColors.faint,
  );
  static const detail = TextStyle(fontSize: 13.5, color: CnsColors.textMuted);
  static const trackNumber = TextStyle(
    fontSize: 13,
    color: CnsColors.faint,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const note = TextStyle(fontSize: 13.5, height: 1.5, color: CnsColors.textMuted);
  static const body = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    height: 1.45,
    letterSpacing: 0,
    color: CnsColors.text,
  );
  static const option = TextStyle(fontSize: 14.5);
  static const paragraph = TextStyle(fontSize: 14, height: 1.5);
  static const subtitle = TextStyle(fontSize: 14, color: CnsColors.textMuted);
  static const intro = TextStyle(fontSize: 15, height: 1.5, color: CnsColors.textMuted);
  static const stateDetail = TextStyle(fontSize: 14.5, height: 1.5, color: CnsColors.textMuted);
  static const label = TextStyle(fontSize: 13, color: CnsColors.textMuted);
  static const small = TextStyle(fontSize: 12, color: CnsColors.faint);
  static const caption = TextStyle(fontSize: 12.5, color: CnsColors.textMuted);
  static const finePrint = TextStyle(fontSize: 13, color: CnsColors.faint, height: 1.5);
  static const field = TextStyle(fontSize: 16, height: 1.4, letterSpacing: 0, color: CnsColors.text);
  static const problem = TextStyle(fontSize: 13.5, height: 1.4, color: CnsColors.red);
  static const button = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.45,
  );
  static const smallButton = TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600);
  static const pill = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  static const accentPill = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: CnsColors.accent);
  static const compactTag = TextStyle(fontSize: 11, fontWeight: FontWeight.w600);
  static const tag = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
  static const badge = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700);
  static const count = TextStyle(fontSize: 11, height: 1.3, fontWeight: FontWeight.w700);
  static const menu = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.45);
  static const notice = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600);
  static const snack = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: CnsColors.background,
    letterSpacing: 0,
  );
}

const cnsOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarColor: CnsColors.bar,
  systemNavigationBarDividerColor: Colors.transparent,
);
OutlineInputBorder fieldBorder(Color color) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(12),
  borderSide: BorderSide(color: color),
);

ThemeData cnsTheme() {
  const scheme = ColorScheme.dark(
    primary: CnsColors.green,
    onPrimary: Colors.white,
    primaryContainer: CnsColors.surface2,
    onPrimaryContainer: CnsColors.accent,
    secondary: CnsColors.accent,
    onSecondary: CnsColors.background,
    secondaryContainer: CnsColors.surface2,
    onSecondaryContainer: CnsColors.text,
    surface: CnsColors.surface,
    surfaceContainer: CnsColors.surface,
    surfaceContainerHighest: CnsColors.surface2,
    onSurface: CnsColors.text,
    onSurfaceVariant: CnsColors.textMuted,
    outline: CnsColors.border,
    outlineVariant: CnsColors.border,
    error: CnsColors.red,
    onError: CnsColors.background,
    surfaceTint: Colors.transparent,
  );
  const size = Size(48, 48);
  const padding = EdgeInsets.symmetric(horizontal: 18, vertical: 8);
  const dialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(22)),
    side: BorderSide(color: CnsColors.border),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _AndroidTransitions(), TargetPlatform.iOS: CupertinoPageTransitionsBuilder()},
    ),
    fontFamily: 'Inter',
    textTheme: const TextTheme(bodyMedium: CnsText.body, bodyLarge: CnsText.field, titleLarge: CnsText.toolbar),
    scaffoldBackgroundColor: CnsColors.background,
    dividerColor: CnsColors.border,
    dividerTheme: const DividerThemeData(color: CnsColors.border, thickness: 1, space: 1),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: CnsColors.accent,
      selectionColor: CnsColors.accent.withAlpha(70),
      selectionHandleColor: CnsColors.accent,
    ),
    appBarTheme: const AppBarTheme(
      systemOverlayStyle: cnsOverlay,
      backgroundColor: CnsColors.background,
      foregroundColor: CnsColors.text,
      toolbarHeight: 60,
      titleSpacing: 6,
      centerTitle: false,
      titleTextStyle: CnsText.toolbar,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: CnsColors.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: size,
        padding: padding,
        textStyle: CnsText.button,
        disabledBackgroundColor: CnsColors.surface,
        disabledForegroundColor: CnsColors.faint,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        padding: padding,
        textStyle: CnsText.button,
        backgroundColor: CnsColors.surface2,
        foregroundColor: CnsColors.text,
        side: const BorderSide(color: CnsColors.border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: size, foregroundColor: CnsColors.accent, textStyle: CnsText.button),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CnsColors.surface,
      hintStyle: CnsText.field.copyWith(color: CnsColors.faint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: fieldBorder(CnsColors.border),
      enabledBorder: fieldBorder(CnsColors.border),
      focusedBorder: fieldBorder(CnsColors.accent),
      errorBorder: fieldBorder(CnsColors.red),
      focusedErrorBorder: fieldBorder(CnsColors.red),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: CnsColors.accent),
    dialogTheme: const DialogThemeData(
      backgroundColor: CnsColors.surface,
      shape: dialogShape,
      elevation: 0,
      barrierColor: CnsColors.scrim,
      titleTextStyle: CnsText.dialog,
      contentTextStyle: CnsText.body,
      insetPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: CnsColors.surface,
      modalBarrierColor: CnsColors.scrim,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      clipBehavior: Clip.antiAlias,
      showDragHandle: false,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: CnsColors.text,
      contentTextStyle: CnsText.snack,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
      insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 18),
    ),
  );
}

class _AndroidTransitions extends ZoomPageTransitionsBuilder {
  const _AndroidTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return super.buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}
