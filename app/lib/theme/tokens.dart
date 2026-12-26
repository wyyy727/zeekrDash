// Flutter design tokens — the current source of truth for v3.
//
// The V2 values were ported from the historical iOS theme (now on dev-v2c),
// including the iOS-calibrated faux-glass colours. Platform-specific shadow
// radii are documented where Flutter's BoxShadow follows the CSS model rather
// than SwiftUI's radius model. Change design values here, not in old clients.

import 'package:flutter/widgets.dart';

import 'app_palette.dart';

/// CJK fallback chain. Inter ships Latin glyphs only; on Web (CanvasKit) the
/// engine does not fall back to system fonts reliably and Google Fonts download
/// can be blocked, so bundle Noto Sans SC locally as the primary fallback.
const List<String> kV2FontFallback = <String>[
  'NotoSansSC',
  'PingFang SC',
  'Microsoft YaHei',
];

/// V2 colour palette — 新版视觉（Ardot 影棚墨绿）默认色值。
///
/// 主题相关色为可变静态字段：根应用监听 `SettingsStore.themeId` 后调用
/// [V2Color.applyPalette] 同步到当前主题；文本与语义警示色保持常量。
abstract final class V2Color {
  // Text.
  static const Color text1 = Color(0xFF1B2233);
  static const Color text2 = Color(0xFF5E6775);
  static const Color text3 = Color(0xFF666F7E);

  // Brand & semantic accents.
  static Color accent = const Color(0xFF0E7C5A);
  static const Color good = Color(0xFF0F7F58);
  static const Color bad = Color(0xFFC0392B);
  static const Color info = Color(0xFF08789F);
  static const Color warn = Color(0xFF8A5A12);
  static const Color muted = Color(0xFF6B7484);

  // Semantic tints.
  static const Color tintWarn = Color(0xFFFEF3E2);
  static const Color tintBad = Color(0xFFFFF1F4);
  static const Color tintGood = Color(0xFFEAF7F1);
  static const Color tintInfo = Color(0xFFE9F6FD);
  static Color tintAccent = const Color(0xFFE6F3ED);
  static const Color tintMuted = Color(0xFFEEF2F0);

  // Screen background stops (新版浅色纯色感底).
  static Color bgTop = const Color(0xFFF4F7F5);
  static Color bgMiddle = const Color(0xFFF2F6F4);
  static Color bgBottom = const Color(0xFFEFF5F2);

  // Hairlines. separator = #1B1F24 @ 7%.
  static const Color separator = Color(0x121B1F24);
  static const Color hairline = Color(0xFFE7EBF3);

  // Background aura (legacy fields kept for compatibility; background no longer paints blobs).
  static const Color auraViolet = Color(0xFFC4B5FD);
  static const Color auraCyan = Color(0xFFA5E8F5);

  // Surfaces — 新版不透明白卡 + 主题淡描边 + 柔和投影.
  static Color glassFill = const Color(0xFFFFFFFF);
  static const Color glassEdge = Color(0xFFFFFFFF); // white 1.0
  static const Color glassEdgeStrong = Color(0xFFFFFFFF);
  static const Color glassHighlight = Color(0x99FFFFFF);
  static const Color glassShadow = Color(0x1F4A5778);

  static Color cardStroke = const Color(0xFFD9EBE3);
  static Color cardShadow = const Color(0x0B0F1F17); // #0F1F17 @ 4.5%

  // Refined silk-surface helpers (derived from palette on applyPalette).
  static Color cardFillBottom = const Color(0xFFFAFCFB);
  static Color cardShadowAccent = const Color(0x0E0E7C5A);
  static Color accentSoft = const Color(0x1A0E7C5A);
  static Color gold = const Color(0xFFC9973B);
  static Color goldSoft = const Color(0x24C9973B);

  // Charts.
  static Color barMileageTop = const Color(0xFF6CCBA9);
  static Color barMileageBottom = const Color(0xFF0E7C5A);
  static const Color barDynTop = Color(0xFFFFD49A);
  static const Color barDynBottom = Color(0xFFF99FB8);
  static Color barStatTop = const Color(0xFF46B48C);
  static Color barStatBottom = const Color(0xFF0E7C5A);
  static const Color placeholderFill = Color(0x091B2233);
  static const Color placeholderStroke = Color(0x331B2233);
  static const Color tipBackground = Color(0xE6171C2C);
  static const Color skeletonFill = Color(0xFFFFFFFF);

  // SOC ring.
  static const Color ringTrack = Color(0x0D1B2233);
  static const Color socRingGreen = Color(0xFF7CE8B5);
  static const Color socRingCyan = Color(0xFF7EDCEE);
  static const Color socRingViolet = Color(0xFFB9A5FF);

  // OCR / sheet surfaces.
  static const Color ocrWarnText = Color(0xFFA8791A);
  static const Color ocrWarnFill = Color(0x29F2994A);
  static const Color confText = Color(0xFF08789F);
  static const Color confFill = Color(0xFFE9F6FD);
  static const Color inputFill = Color(0x0A1B2233);
  static Color chipFill = const Color(0xFFE6F3ED);
  static const Color softFill = Color(0x73FFFFFF);

  // Bottom tab bar — 新版不透明白胶囊 + 主题淡描边.
  static Color tabBarTop = const Color(0xFFFFFFFF);
  static Color tabBarBottom = const Color(0xFFFFFFFF);
  static Color tabBarBorder = const Color(0xFFD9EBE3);
  static const Color tabBarInsetA = Color(0xE6FFFFFF);
  static const Color tabBarInsetB = Color(0x73FFFFFF);
  static const Color tabBarInsetDark = Color(0x1F4A5778);
  static const Color tabBarShadowA = Color(0x174A5778);
  static const Color tabBarShadowB = Color(0x3D4A5778);

  static void applyPalette(AppPalette p) {
    accent = p.accent;
    tintAccent = p.tint;
    bgTop = p.bgTop;
    bgMiddle = p.bgMiddle;
    bgBottom = p.bgBottom;
    cardStroke = p.cardStroke;
    glassFill = const Color(0xFFFFFFFF);
    tabBarTop = const Color(0xFFFFFFFF);
    tabBarBottom = const Color(0xFFFFFFFF);
    tabBarBorder = p.cardStroke;
    barMileageTop = p.barMileageTop;
    barMileageBottom = p.barMileageBottom;
    barStatTop = p.barStatTop;
    barStatBottom = p.barStatBottom;
    chipFill = p.tint;
    cardFillBottom = Color.alphaBlend(
      p.tint.withValues(alpha: 0.34),
      const Color(0xFFFFFFFF),
    );
    cardShadowAccent = p.accent.withValues(alpha: 0.075);
    accentSoft = p.accent.withValues(alpha: 0.12);
    cardStroke = Color.alphaBlend(
      p.cardStroke.withValues(alpha: 0.82),
      const Color(0xFFFFFFFF),
    );
  }
}

/// V2 spacing, radii, sizes and shadows.
abstract final class V2Metrics {
  /// Design reference width. Aura x positions scale with width / 390.
  static const double designWidth = 390;

  // Layout.
  static const double cardRadius = 20;
  static const double cardPadding = 16;
  static const double screenPadding = 16;
  static const double screenGap = 16;
  static const double dashGap = 12;
  static const double contentTopPadding = 56; // .wrap top (cards start at 64)
  static const double dashboardInnerTopGap = 8; // .v2-dash margin-top
  static const double dashboardBottomPadding = 16;
  static const double screenBottomClearance = 105; // 56 + 16 + 8 + 12 + ...

  // Cards: CSS box-shadow `0 8px 24px`; V2Theme's SwiftUI radius 12 is a
  // platform-specific value, Flutter BoxShadow uses the CSS-style blur here.
  static const double cardShadowBlur = 24;
  static const double cardShadowOffsetY = 8;
  static const double cardShadowRadiusSwiftUI = 12;

  // Top bar (HTML .topbar is display:none; only the right-aligned v2-head
  // row with source pill + updated caption is visible on real screens).
  static const double topBarHeight = 36;
  static const double topBarGap = 8;

  // Month chip.
  static const double monthChipHeight = 32;
  static const double monthChipRadius = 14;
  static const double monthChipMinWidth = 100;

  // Bottom tab bar.
  static const double tabBarHeight = 62;
  static const double tabBarRadius = 36;
  static const double tabItemWidth = 62;
  static const double tabItemHeight = 54;
  static const double tabIconSize = 24;
  static const double tabItemGap = 4.5;
  static const double tabBarSideInset = 21;
  static const double tabBarTopPadding = 12;
  static const double tabBarBottomGap = 14;
  static const double tabBarContentGap = 29; // gap between content and pill
  static const double tabBarClearance = 105; // 14 + 62 + 29
  static const double tabBarBorderWidth = 1.5;
  static const double tabBarBlurSigma = 28; // CSS backdrop-filter blur(28px)

  // Rounded bar primitives.
  static const double barRadius = 4;

  // Segmented control.
  static const double segWidth = 108;
  static const double segHeight = 30;
  static const double segInset = 3;
  static const double segRadius = 15;
  static const double segThumbRadius = 12;

  // Summary rows.
  static const double sumRowGap = 14;
  static const double sumColGap = 12;

  // Bar chart (index-v2.html .v2-chart-card / .v2-bar-*).
  static const double chartBarHeight = 132; // 7-day column container
  static const double chartBarHeightCompact = 120; // 30-day
  static const double chartValueHeight = 13; // .vt line box
  static const double chartValueGap = 4;
  static const double chartBarMarginBottom = 3;
  static const double chartPlotHeight = 112; // 132 - 13 - 4 - 3
  static const double chartPlotHeightCompact = 120;
  static const double chartBarWidth = 26;
  static const double chartBarWidthCompact = 20;
  static const double chartBarGap = 30;
  static const double chartBarGapCompact = 12;
  static const double chartYAxisWidth = 30;
  static const double chartAxisGap = 8;
  static const double chartXAxisHeight = 16;
  static const double chartPlaceholderWidth = 8;
  static const double chartMinBarHeight = 2;
  static const double chartStackMinSegment = 2;
}

/// Duration and curve tokens. Values come from the HTML bar-chart CSS
/// (`@keyframes v2BarGrow`, `.v2-bar .vt`, `.v2-bars` stagger) and the tab
/// press feedback. Used by P3 motion; defined now so the Spike has no magic
/// numbers waiting to be invented later.
abstract final class V2Motion {
  static const Duration barGrow = Duration(milliseconds: 520);
  static const Cubic barGrowCurve = Cubic(0.22, 0.61, 0.36, 1.0);

  static const Duration barLabelIn = Duration(milliseconds: 360);
  static const Cubic barLabelCurve = Cubic(0.0, 0.0, 0.58, 1.0); // ease-out
  static const Duration barLabelDelay = Duration(milliseconds: 120);

  static const Duration barStagger = Duration(milliseconds: 44);
  static const Duration barStaggerCap = Duration(milliseconds: 300);

  static const Duration tabPress = Duration(milliseconds: 100);
  static const double tabPressedScale = 0.96;
}

/// A text style spec matching V2Theme's (size, weight, lineHeight, tracking).
///
/// Flutter's [TextStyle.height] is a multiplier, so the spec converts
/// lineHeight / size and distributes leading evenly like CSS half-leading.
/// Use [style] to instantiate a [TextStyle]; set [tabular] for numeric
/// displays that must keep equal-width digits (Inter `tnum`).
@immutable
class V2TextSpec {
  final double size;
  final FontWeight weight;
  final double lineHeight;
  final double tracking;

  const V2TextSpec(this.size, this.weight, this.lineHeight, this.tracking);

  double get height => lineHeight / size;

  V2TextSpec scaled(double factor) =>
      V2TextSpec(size * factor, weight, lineHeight * factor, tracking);

  V2TextSpec bumped(double delta) =>
      V2TextSpec(size + delta, weight, lineHeight + delta, tracking);

  V2TextSpec copyWith({
    double? size,
    FontWeight? weight,
    double? lineHeight,
    double? tracking,
  }) => V2TextSpec(
    size ?? this.size,
    weight ?? this.weight,
    lineHeight ?? this.lineHeight,
    tracking ?? this.tracking,
  );

  TextStyle style({Color color = V2Color.text1, bool tabular = false}) =>
      TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: kV2FontFallback,
        fontSize: size,
        fontWeight: weight,
        height: height,
        leadingDistribution: TextLeadingDistribution.even,
        letterSpacing: tracking,
        color: color,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      );
}

/// Typography scale — full port of V2Theme's V2Type.
///
/// Static styles are `const V2TextSpec(size, weight, lineHeight, tracking)`.
abstract final class V2Type {
  // Dashboard & shared.
  static const hero26 = V2TextSpec(26, FontWeight.w700, 31, -0.4);
  static const title14 = V2TextSpec(14, FontWeight.w600, 20, 0);
  static const body15 = V2TextSpec(15, FontWeight.w600, 22, 0);
  static const body14 = V2TextSpec(14, FontWeight.w400, 20, 0);
  static const num16 = V2TextSpec(16, FontWeight.w600, 22, 0);
  static const text13 = V2TextSpec(13, FontWeight.w400, 19, 0);
  static const text12 = V2TextSpec(12, FontWeight.w500, 16, 0);
  static const item12 = V2TextSpec(12, FontWeight.w500, 15, 0);
  static const label11 = V2TextSpec(11, FontWeight.w500, 14, 0);
  static const chip11 = V2TextSpec(11, FontWeight.w600, 14, 0);
  static const note11 = V2TextSpec(11, FontWeight.w500, 16, 0);

  // Trips.
  static const title28 = V2TextSpec(28, FontWeight.w700, 34, -0.4);
  static const month13 = V2TextSpec(13, FontWeight.w600, 16, 0);
  static const sumKey = V2TextSpec(11, FontWeight.w500, 14, 0);
  static const sumValue = V2TextSpec(16, FontWeight.w600, 22, 0);
  static const segLabel = V2TextSpec(12, FontWeight.w500, 18, 0);
  static const segLabelOn = V2TextSpec(12, FontWeight.w600, 18, 0);
  static const legLabel = V2TextSpec(10, FontWeight.w500, 14, 0);
  static const axis10 = V2TextSpec(10, FontWeight.w500, 13, 0);
  static const xAxis11 = V2TextSpec(11, FontWeight.w500, 16, 0);
  static const tip11 = V2TextSpec(11, FontWeight.w500, 15, 0);
  static const emptyTitle = V2TextSpec(16, FontWeight.w600, 22, 0);
  static const emptyDesc = V2TextSpec(12, FontWeight.w400, 18, 0);
  static const wallDesc = V2TextSpec(12.5, FontWeight.w400, 18, 0);
  static const button14 = V2TextSpec(14, FontWeight.w600, 20, 0);

  // Charging & costs.
  static const hero34 = V2TextSpec(34, FontWeight.w700, 38, 0);
  static const amt19 = V2TextSpec(19, FontWeight.w600, 26, 0);
  static const body14m = V2TextSpec(14, FontWeight.w500, 20, 0);
  static const stat15 = V2TextSpec(15, FontWeight.w500, 22, 0);
  static const note11b = V2TextSpec(11, FontWeight.w500, 17, 0);

  // Settings.
  static const setName16 = V2TextSpec(16, FontWeight.w600, 21, 0);
  static const setSub13 = V2TextSpec(13, FontWeight.w500, 17, 0);
  static const setRowT2 = V2TextSpec(12, FontWeight.w500, 16, 0);
  static const text13m = V2TextSpec(13, FontWeight.w500, 19, 0);

  // OCR sheet.
  static const grantChip = V2TextSpec(12.5, FontWeight.w500, 17, 0);
  static const ocrCand = V2TextSpec(12.5, FontWeight.w400, 18, 0);
  static const ocrCandOn = V2TextSpec(12.5, FontWeight.w600, 18, 0);
  static const ocrSide = V2TextSpec(11.5, FontWeight.w500, 16, 0);
  static const dupBadge = V2TextSpec(10.5, FontWeight.w500, 14, 0);
  static const ocrTitle16 = V2TextSpec(16, FontWeight.w600, 22, 0);
  static const ocrSub12 = V2TextSpec(12, FontWeight.w400, 18, 0);
  static const ocrRowTop12 = V2TextSpec(12, FontWeight.w400, 17, 0);
  static const ocrStation13 = V2TextSpec(13, FontWeight.w600, 18, 0);
  static const ocrConf11 = V2TextSpec(11, FontWeight.w500, 14, 0);
  static const ocrWarn115 = V2TextSpec(11.5, FontWeight.w400, 17, 0);
  static const ocrLabel105 = V2TextSpec(10.5, FontWeight.w400, 15, 0);
  static const ocrInput14 = V2TextSpec(14, FontWeight.w400, 20, 0);
  static const ocrUnit12 = V2TextSpec(12, FontWeight.w400, 18, 0);
  static const nocandT14 = V2TextSpec(14, FontWeight.w600, 20, 0);
  static const ocrPrimary15 = V2TextSpec(15, FontWeight.w600, 20, 0);
  static const ocrAct14 = V2TextSpec(14, FontWeight.w600, 20, 0);
  static const btn15 = V2TextSpec(15, FontWeight.w600, 20, 0);

  // Alerts & navigation.
  static const alert10 = V2TextSpec(10, FontWeight.w600, 14, 0);
  static const nav15 = V2TextSpec(15, FontWeight.w400, 20, 0);
  static const toast12 = V2TextSpec(12.5, FontWeight.w400, 18, 0);
  static const badge13 = V2TextSpec(13, FontWeight.w600, 18, 0);
  static const foot11 = V2TextSpec(11, FontWeight.w400, 16, 0);
  static const recName13 = V2TextSpec(13, FontWeight.w600, 19, 0);
  static const label12 = V2TextSpec(12, FontWeight.w500, 18, 0);
  static const alertTitle16 = V2TextSpec(16, FontWeight.w600, 22, 0);
  static const alertMsg = V2TextSpec(12.5, FontWeight.w400, 19, 0);
  static const alertBtn = V2TextSpec(13, FontWeight.w600, 18, 0);

  // Stations.
  static const stName13 = V2TextSpec(13, FontWeight.w600, 17.5, 0);
  static const stUnit11 = V2TextSpec(11, FontWeight.w500, 15, 0);
  static const stMeta11 = V2TextSpec(11, FontWeight.w500, 16.5, 0);
  static const stTag10 = V2TextSpec(10, FontWeight.w500, 13.5, 0);
  static const stPeriod11 = V2TextSpec(11, FontWeight.w500, 16, 0);
  static const stPeriodNow11 = V2TextSpec(11, FontWeight.w600, 16, 0);
  static const stInfo11 = V2TextSpec(11, FontWeight.w500, 16, 0);
  static const stNote11 = V2TextSpec(11, FontWeight.w500, 16.5, 0);
  static const stBtn13 = V2TextSpec(13, FontWeight.w600, 18, 0);

  // Pickers.
  static const pickTag10 = V2TextSpec(10, FontWeight.w600, 14, 0);
  static const navSm11 = V2TextSpec(11, FontWeight.w600, 16, 0);
}
