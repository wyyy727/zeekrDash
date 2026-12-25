import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 外观主题（对应 Ardot 新版设计稿「04 主题更换 · 外观主题」三选项）。
enum AppThemeKind { studio, river, snow }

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

  /// 持久化 key 值（'studio' / 'river' / 'snow'）。
  final String id;

  /// 完整名称，如「影棚墨绿」。
  final String label;

  /// Hero 主题胶囊短名，如「影棚」。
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
  static const AppPalette studio = AppPalette(
    kind: AppThemeKind.studio,
    id: 'studio',
    label: '影棚墨绿',
    shortLabel: '影棚',
    description: '棚拍墨绿车影，清爽白卡',
    accent: Color(0xFF0E7C5A),
    tint: Color(0xFFE6F3ED),
    bgTop: Color(0xFFF4F7F5),
    bgMiddle: Color(0xFFF2F6F4),
    bgBottom: Color(0xFFEFF5F2),
    cardStroke: Color(0xFFD9EBE3),
    heroAsset: 'assets/images/theme-studio.jpg',
    barStatTop: Color(0xFF46B48C),
    barStatBottom: Color(0xFF0E7C5A),
    barMileageTop: Color(0xFF6CCBA9),
    barMileageBottom: Color(0xFF0E7C5A),
  );

  static const AppPalette river = AppPalette(
    kind: AppThemeKind.river,
    id: 'river',
    label: '冰河暮蓝',
    shortLabel: '冰河',
    description: '冰原暮色，通透暮蓝主色',
    accent: Color(0xFF1677A8),
    tint: Color(0xFFE5F2F9),
    bgTop: Color(0xFFF3F8FB),
    bgMiddle: Color(0xFFF0F6FA),
    bgBottom: Color(0xFFEBF4FA),
    cardStroke: Color(0xFFD5E9F3),
    heroAsset: 'assets/images/theme-river.jpg',
    barStatTop: Color(0xFF5AAFD6),
    barStatBottom: Color(0xFF1677A8),
    barMileageTop: Color(0xFF7DC7E8),
    barMileageBottom: Color(0xFF1677A8),
  );

  static const AppPalette snow = AppPalette(
    kind: AppThemeKind.snow,
    id: 'snow',
    label: '雪原晨雾',
    shortLabel: '雪原',
    description: '雪原晨光，暖棕琥珀主色',
    accent: Color(0xFFB4762B),
    tint: Color(0xFFF8EFE3),
    bgTop: Color(0xFFFAF7F2),
    bgMiddle: Color(0xFFF8F4EE),
    bgBottom: Color(0xFFF5F0E8),
    cardStroke: Color(0xFFEFE3D2),
    heroAsset: 'assets/images/theme-snow.jpg',
    barStatTop: Color(0xFFD8A45E),
    barStatBottom: Color(0xFFB4762B),
    barMileageTop: Color(0xFFE7C285),
    barMileageBottom: Color(0xFFB4762B),
  );

  static const List<AppPalette> all = <AppPalette>[studio, river, snow];

  static AppPalette byId(String id) {
    for (final AppPalette p in all) {
      if (p.id == id) return p;
    }
    return studio;
  }
}
