// P3 Flutter theme — locked to light mode, no Dynamic Type, no dark variant.
//
// The V2 Swift app never supported dark mode or Dynamic Type. V2Type specs are
// the source of truth for typography; Material's TextTheme slots are mapped to
// the closest V2 spec so third-party widgets inherit coherent text styles
// without ever scaling with the OS font-size preference.

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class V2Theme {
  /// Explicitly locked: the app ignores platform brightness.
  static const ThemeMode mode = ThemeMode.light;
  static const Brightness brightness = Brightness.light;

  /// Material TextTheme slots → V2Type specs (nearest role, same values).
  static TextTheme textTheme({double textScaleFactor = 1.0}) {
    TextStyle spec(V2TextSpec s, {Color color = V2Color.text1}) =>
        s.scaled(textScaleFactor).style(color: color);
    return TextTheme(
      displayLarge: spec(V2Type.title28),
      headlineLarge: spec(V2Type.hero34),
      headlineMedium: spec(V2Type.hero26),
      titleLarge: spec(V2Type.ocrTitle16),
      titleMedium: spec(V2Type.setName16),
      titleSmall: spec(V2Type.title14),
      bodyLarge: spec(V2Type.body15),
      bodyMedium: spec(V2Type.body14, color: V2Color.text2),
      bodySmall: spec(V2Type.text13, color: V2Color.text2),
      labelLarge: spec(V2Type.button14),
      labelMedium: spec(V2Type.text12, color: V2Color.text2),
      labelSmall: spec(V2Type.label11, color: V2Color.text3),
    );
  }

  /// The single ThemeData used by the app. `textScaleFactor` is pinned to 1.0
  /// by wrapping the app in a fixed MediaQuery (see [withFixedTextScale]).
  static ThemeData light() => ThemeData(
    brightness: brightness,
    fontFamily: 'Inter',
    fontFamilyFallback: kV2FontFallback,
    colorScheme: ColorScheme.fromSeed(
      seedColor: V2Color.accent,
      brightness: brightness,
    ),
    scaffoldBackgroundColor: V2Color.bgBottom,
    textTheme: textTheme(),
    useMaterial3: true,
    splashFactory: NoSplash.splashFactory,
  );

  /// Dynamic Type is explicitly out of scope (user decision 2026-12-22).
  /// Pin text scaling to 1.0 so the V2 pixel geometry never drifts.
  static Widget withFixedTextScale(
    BuildContext context, {
    required Widget child,
  }) {
    final MediaQueryData mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: const TextScaler.linear(1.0)),
      child: child,
    );
  }
}
