import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 外观主题：「宋画四时 · 绢本暗色」四季车模联动主题。
enum AppThemeKind { seasonSpring, seasonSummer, seasonAutumn, seasonWinter }

@immutable
class AppPalette {
  const AppPalette({
    required this.kind,
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.accent,
    required this.tint,
    required this.bgTop,
    required this.bgMiddle,
    required this.bgBottom,
    required this.cardStroke,
    required this.heroAsset,
    required this.barStatTop,
    required this.barStatBottom,
    required this.barMileageTop,
    required this.barMileageBottom,
  });

  final AppThemeKind kind;

  /// 持久化 key 值（见 `AppPalettes.all`）。
  final String id;

  /// 完整名称，如「杏雨江南」。
  final String label;

  /// Hero 主题胶囊短名，如「杏雨江南」。
  final String shortLabel;
  final String description;

  final Color accent;
  final Color tint;

  final Color bgTop;
  final Color bgMiddle;
  final Color bgBottom;
  final Color cardStroke;

  final String heroAsset;

  final Color barStatTop;
  final Color barStatBottom;
  final Color barMileageTop;
  final Color barMileageBottom;
}

abstract final class AppPalettes {
  static const AppPalette seasonSpring = AppPalette(
    kind: AppThemeKind.seasonSpring,
    id: 'season_spring',
    label: '杏雨江南',
    shortLabel: '杏雨江南',
    description: '绢本淡设色，樱瓣薄雾配柔粉主色',
    accent: Color(0xFFB85470),
    tint: Color(0xFFF9EBEF),
    bgTop: Color(0xFFF8F3F5),
    bgMiddle: Color(0xFFF6F0F2),
    bgBottom: Color(0xFFF3ECEE),
    cardStroke: Color(0xFFF0DDE3),
    heroAsset: 'assets/images/season_spring.webp',
    barStatTop: Color(0xFFE59BB0),
    barStatBottom: Color(0xFFB85470),
    barMileageTop: Color(0xFFEBB3C2),
    barMileageBottom: Color(0xFFB85470),
  );

  static const AppPalette seasonSummer = AppPalette(
    kind: AppThemeKind.seasonSummer,
    id: 'season_summer',
    label: '竹露清风',
    shortLabel: '竹露清风',
    description: '青绿山水，月下竹影配石绿主色',
    accent: Color(0xFF177A66),
    tint: Color(0xFFE4F4EF),
    bgTop: Color(0xFFF2F8F6),
    bgMiddle: Color(0xFFEFF6F3),
    bgBottom: Color(0xFFEAF4F0),
    cardStroke: Color(0xFFD3EAE2),
    heroAsset: 'assets/images/season_summer.webp',
    barStatTop: Color(0xFF49B298),
    barStatBottom: Color(0xFF177A66),
    barMileageTop: Color(0xFF7CCBB8),
    barMileageBottom: Color(0xFF177A66),
  );

  static const AppPalette seasonAutumn = AppPalette(
    kind: AppThemeKind.seasonAutumn,
    id: 'season_autumn',
    label: '霜叶流金',
    shortLabel: '霜叶流金',
    description: '浅绛山水，红枫金桂配朱砂赭主色',
    accent: Color(0xFFC05232),
    tint: Color(0xFFFBEDE7),
    bgTop: Color(0xFFFAF5F1),
    bgMiddle: Color(0xFFF8F2ED),
    bgBottom: Color(0xFFF5EEE8),
    cardStroke: Color(0xFFF0DCD1),
    heroAsset: 'assets/images/season_autumn.webp',
    barStatTop: Color(0xFFE59262),
    barStatBottom: Color(0xFFC05232),
    barMileageTop: Color(0xFFECA87E),
    barMileageBottom: Color(0xFFC05232),
  );

  static const AppPalette seasonWinter = AppPalette(
    kind: AppThemeKind.seasonWinter,
    id: 'season_winter',
    label: '寒梅映雪',
    shortLabel: '寒梅映雪',
    description: '水墨雪景，寒梅落雪配梅红主色',
    accent: Color(0xFFB8323A),
    tint: Color(0xFFFBECEE),
    bgTop: Color(0xFFF2F6FA),
    bgMiddle: Color(0xFFF0F4F9),
    bgBottom: Color(0xFFEBF1F7),
    cardStroke: Color(0xFFDEE7F0),
    heroAsset: 'assets/images/season_winter.webp',
    barStatTop: Color(0xFFE07278),
    barStatBottom: Color(0xFFB8323A),
    barMileageTop: Color(0xFFEB9599),
    barMileageBottom: Color(0xFFB8323A),
  );

  static const List<AppPalette> all = <AppPalette>[
    seasonSpring,
    seasonSummer,
    seasonAutumn,
    seasonWinter,
  ];

  static AppPalette byId(String id) {
    for (final AppPalette p in all) {
      if (p.id == id) return p;
    }
    return seasonSpring;
  }
}
