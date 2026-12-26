import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// 「宋画四时 · 绢本暗色」四季车模背景主题。
enum CarSeason { spring, summer, autumn, winter }

/// 外观主题 id 与车模背景季节的对应关系（未知 id 回退到默认「杏雨江南」）。
CarSeason carSeasonForThemeId(String themeId) {
  switch (themeId) {
    case 'season_summer':
      return CarSeason.summer;
    case 'season_autumn':
      return CarSeason.autumn;
    case 'season_winter':
      return CarSeason.winter;
    case 'season_spring':
    default:
      return CarSeason.spring;
  }
}

extension CarSeasonInfo on CarSeason {
  /// 按近似节气交接日（立春 2/4、立夏 5/5、立秋 8/7、立冬 11/7）推算季节。
  static CarSeason forDate(DateTime date) {
    final int md = date.month * 100 + date.day;
    if (md >= 204 && md < 505) return CarSeason.spring;
    if (md >= 505 && md < 807) return CarSeason.summer;
    if (md >= 807 && md < 1107) return CarSeason.autumn;
    return CarSeason.winter;
  }

  String get poeticName {
    switch (this) {
      case CarSeason.spring:
        return '杏雨江南';
      case CarSeason.summer:
        return '竹露清风';
      case CarSeason.autumn:
        return '霜叶流金';
      case CarSeason.winter:
        return '寒梅映雪';
    }
  }

  String get sceneSubtitle {
    switch (this) {
      case CarSeason.spring:
        return '绢本淡设色 · 樱瓣逐风';
      case CarSeason.summer:
        return '青绿山水 · 月下流萤';
      case CarSeason.autumn:
        return '浅绛山水 · 枫影金桂';
      case CarSeason.winter:
        return '水墨雪景 · 寒梅落雪';
    }
  }

  /// 胶囊圆点与选中态强调色（取自各季主色）。
  Color get accentColor {
    switch (this) {
      case CarSeason.spring:
        return const Color(0xFFF4B8C4);
      case CarSeason.summer:
        return const Color(0xFF6ED3A6);
      case CarSeason.autumn:
        return const Color(0xFFE8744F);
      case CarSeason.winter:
        return const Color(0xFFE35D66);
    }
  }

  String get assetPath {
    switch (this) {
      case CarSeason.spring:
        return 'assets/images/season_spring.webp';
      case CarSeason.summer:
        return 'assets/images/season_summer.webp';
      case CarSeason.autumn:
        return 'assets/images/season_autumn.webp';
      case CarSeason.winter:
        return 'assets/images/season_winter.webp';
    }
  }

  /// 左侧阅读暗角与兜底色（对应各季绢本深底色）。
  Color get scrimColor {
    switch (this) {
      case CarSeason.spring:
        return const Color(0xFF101E1A);
      case CarSeason.summer:
        return const Color(0xFF08141D);
      case CarSeason.autumn:
        return const Color(0xFF1B1210);
      case CarSeason.winter:
        return const Color(0xFF10161D);
    }
  }
}

/// 四季山水底图 + 程序化季节粒子（花瓣/流萤/落叶/落雪）动态背景，垫在透明清屏的
/// `SceneView` 下面：
/// - 底图为本地 AI 绘制的无道路、无车绢本山水 WebP，切季时 900ms 淡入淡出；
/// - 粒子用整数周期相位驱动，15s 循环首尾完全无缝，不会跳变；
/// - 车底带柔和接地椭圆阴影，帮助 3D 车模落在坡地/台地/雪面上；
/// - 左侧叠加暗色阅读遮罩，保证续航/车名/锁车文字清晰；
/// - 测试环境或系统「减弱动态效果」开启时静态化，不跑无限 ticker。
class CarModelBackdrop extends StatefulWidget {
  const CarModelBackdrop({
    super.key,
    required this.accent,
    this.season = CarSeason.spring,
  });

  final Color accent;
  final CarSeason season;

  @override
  State<CarModelBackdrop> createState() => _CarModelBackdropState();
}

/// flutter_tester 只注入环境变量 `Platform.environment['FLUTTER_TEST']`，
/// 并未注入 `--dart-define=FLUTTER_TEST`；用测试 Binding 类型判断可同时覆盖
/// VM 与 Web 测试且不引入 `dart:io`（避免 Web 编译失败）。
bool isRunningInFlutterTest() {
  if (const bool.fromEnvironment('FLUTTER_TEST')) return true;
  return WidgetsBinding.instance.runtimeType.toString().contains(
    'TestWidgetsFlutterBinding',
  );
}

class _CarModelBackdropState extends State<CarModelBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 15),
    value: 0.18,
  );

  bool _shouldAnimate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shouldAnimate =
        !isRunningInFlutterTest() && !MediaQuery.disableAnimationsOf(context);
    if (_shouldAnimate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: widget.season.scrimColor,
                child: AnimatedSwitcher(
                  duration: _shouldAnimate
                      ? const Duration(milliseconds: 900)
                      : Duration.zero,
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: Image.asset(
                    widget.season.assetPath,
                    key: ValueKey<CarSeason>(widget.season),
                    fit: BoxFit.cover,
                    alignment: const Alignment(0.1, 0),
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stackTrace) =>
                        ColoredBox(color: widget.season.scrimColor),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: SeasonOverlayPainter(
                  animation: _controller,
                  season: widget.season,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParticleSpec {
  const _ParticleSpec({
    required this.x,
    required this.y,
    required this.phase,
    required this.size,
    required this.fallCycles,
    required this.swayCycles,
    required this.swayAmp,
    required this.spinCycles,
    required this.alpha,
    required this.colorIndex,
  });

  final double x;
  final double y;
  final double phase;
  final double size;
  final int fallCycles;
  final int swayCycles;
  final double swayAmp;
  final int spinCycles;
  final double alpha;
  final int colorIndex;
}

List<_ParticleSpec> _buildSpecs(
  int seed,
  int count, {
  double minY = 0.0,
  double maxY = 1.0,
}) {
  final math.Random rng = math.Random(seed);
  final List<_ParticleSpec> list = <_ParticleSpec>[];
  for (int i = 0; i < count; i++) {
    list.add(
      _ParticleSpec(
        x: rng.nextDouble(),
        y: minY + rng.nextDouble() * (maxY - minY),
        phase: rng.nextDouble(),
        size: 0.65 + rng.nextDouble() * 0.7,
        fallCycles: 1 + (i % 2),
        swayCycles: 1 + (i % 3),
        swayAmp: 0.012 + rng.nextDouble() * 0.028,
        spinCycles: 1 + (i % 3),
        alpha: 0.5 + rng.nextDouble() * 0.5,
        colorIndex: i % 3,
      ),
    );
  }
  return list;
}

final Map<CarSeason, List<_ParticleSpec>> _seasonSpecs =
    <CarSeason, List<_ParticleSpec>>{
      CarSeason.spring: _buildSpecs(202601, 26),
      CarSeason.summer: _buildSpecs(202602, 28, minY: 0.18, maxY: 0.78),
      CarSeason.autumn: _buildSpecs(202603, 22),
      CarSeason.winter: _buildSpecs(202604, 88),
    };

class SeasonOverlayPainter extends CustomPainter {
  SeasonOverlayPainter({required this.animation, required this.season})
    : super(repaint: animation);

  final Animation<double> animation;
  final CarSeason season;

  static const double _twoPi = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    if (w <= 0 || h <= 0) return;
    final double t = animation.value;

    // 1. 车后方柔和环境光晕与车底接地阴影（帮助 3D 车融入自然坡地）
    _paintGroundAndHalo(canvas, w, h, t);

    // 2. 季节粒子（分布在画面中右部为主，少挡左侧文字）
    switch (season) {
      case CarSeason.spring:
        _paintMistDrift(canvas, w, h, t, const Color(0xFFE9F2EC), 0.07);
        _paintPetals(canvas, w, h, t);
      case CarSeason.summer:
        _paintMistDrift(canvas, w, h, t, const Color(0xFF9ED8D0), 0.05);
        _paintFireflies(canvas, w, h, t);
      case CarSeason.autumn:
        _paintMistDrift(canvas, w, h, t, const Color(0xFFF0C98A), 0.05);
        _paintLeaves(canvas, w, h, t);
        _paintGoldenDust(canvas, w, h, t);
      case CarSeason.winter:
        _paintSnow(canvas, w, h, t);
    }

    // 3. 左侧阅读暗角（压在粒子上层，确保文字区干净清晰）
    final Color scrim = season.scrimColor;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w * 0.56, 0),
          <Color>[
            scrim.withValues(alpha: 0.78),
            scrim.withValues(alpha: 0.46),
            scrim.withValues(alpha: 0),
          ],
          const <double>[0.0, 0.46, 1.0],
        ),
    );
  }

  void _paintGroundAndHalo(Canvas canvas, double w, double h, double t) {
    // 车体后方极淡的氛围柔光
    final Color haloColor = switch (season) {
      CarSeason.spring => const Color(0xFFF6C6D3),
      CarSeason.summer => const Color(0xFFB8F0E6),
      CarSeason.autumn => const Color(0xFFF3C98B),
      CarSeason.winter => const Color(0xFFDCEBF7),
    };
    final double pulse = 0.5 + 0.5 * math.sin(_twoPi * t);
    canvas.drawCircle(
      Offset(w * 0.65, h * 0.71),
      w * 0.32,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = ui.Gradient.radial(
          Offset(w * 0.65, h * 0.71),
          w * 0.32,
          <Color>[
            haloColor.withValues(alpha: 0.11 + 0.03 * pulse),
            haloColor.withValues(alpha: 0.04),
            haloColor.withValues(alpha: 0),
          ],
          const <double>[0.0, 0.5, 1.0],
        ),
    );

    // 车底柔和接地椭圆影（径向渐变，随坡地平缓铺开）
    final Offset groundCenter = Offset(w * 0.66, h * 0.83);
    canvas.save();
    canvas.translate(groundCenter.dx, groundCenter.dy);
    canvas.scale(1.0, 0.13);
    canvas.drawCircle(
      Offset.zero,
      w * 0.24,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          w * 0.24,
          <Color>[
            const Color(0xFF050A08).withValues(alpha: 0.38),
            const Color(0xFF050A08).withValues(alpha: 0.18),
            const Color(0xFF050A08).withValues(alpha: 0),
          ],
          const <double>[0.0, 0.55, 1.0],
        ),
    );
    canvas.restore();
  }

  void _paintMistDrift(
    Canvas canvas,
    double w,
    double h,
    double t,
    Color color,
    double alpha,
  ) {
    final double drift = math.sin(_twoPi * t) * w * 0.05;
    final Paint paint = Paint()..blendMode = BlendMode.screen;
    for (int i = 0; i < 2; i++) {
      final double dir = i == 0 ? 1.0 : -1.0;
      final Offset center = Offset(
        w * (0.52 + i * 0.18) + drift * dir,
        h * (0.58 + i * 0.06),
      );
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(1.0, 0.22);
      paint.shader = ui.Gradient.radial(
        Offset.zero,
        w * 0.42,
        <Color>[
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.35),
          color.withValues(alpha: 0),
        ],
        const <double>[0.0, 0.5, 1.0],
      );
      canvas.drawCircle(Offset.zero, w * 0.42, paint);
      canvas.restore();
    }
  }

  void _paintPetals(Canvas canvas, double w, double h, double t) {
    const List<Color> colors = <Color>[
      Color(0xFFF4B8C4),
      Color(0xFFE8A6B8),
      Color(0xFFF9D5DE),
    ];
    final List<_ParticleSpec> specs = _seasonSpecs[CarSeason.spring]!;
    for (int i = 0; i < specs.length; i++) {
      final _ParticleSpec s = specs[i];
      final double progress = (s.y + t * s.fallCycles) % 1.0;
      final double py = (progress - 0.12) * h * 1.24;
      final double px =
          w * (0.30 + s.x * 0.68) +
          math.sin(_twoPi * (t * s.swayCycles + s.phase)) * (w * s.swayAmp + 8);
      final double angle =
          _twoPi * (t * s.spinCycles + s.phase) +
          0.5 * math.sin(_twoPi * (t * 2 + s.phase));
      final double flip = math.cos(_twoPi * (t * s.fallCycles + s.phase));

      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(angle);
      canvas.scale(1.0, 0.35 + 0.65 * flip.abs());
      final double r = 3.0 + s.size * 2.4;
      final Path petal = Path()
        ..moveTo(0, -r)
        ..cubicTo(r * 0.85, -r * 0.75, r * 0.85, r * 0.7, 0, r)
        ..cubicTo(-r * 0.85, r * 0.7, -r * 0.85, -r * 0.75, 0, -r)
        ..close();
      canvas.drawPath(
        petal,
        Paint()
          ..color = colors[s.colorIndex].withValues(
            alpha: s.alpha * (flip >= 0 ? 0.92 : 0.75),
          ),
      );
      canvas.restore();
    }
  }

  void _paintFireflies(Canvas canvas, double w, double h, double t) {
    final List<_ParticleSpec> specs = _seasonSpecs[CarSeason.summer]!;
    for (int i = 0; i < specs.length; i++) {
      final _ParticleSpec s = specs[i];
      final double px =
          w * (0.32 + s.x * 0.62) +
          math.sin(_twoPi * (t * s.swayCycles + s.phase)) * (w * 0.035 + 6);
      final double py =
          h * (0.18 + s.y * 0.66) +
          math.cos(_twoPi * (t * (s.swayCycles + 1) + s.phase)) * 10.0;
      final double breath =
          0.5 + 0.5 * math.sin(_twoPi * (t * (2 + i % 3) + s.phase));
      final double alpha = (0.2 + 0.8 * breath * breath) * s.alpha;
      final double coreR = 1.2 + s.size * 1.1;

      canvas.drawCircle(
        Offset(px, py),
        coreR * 4.5,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(px, py),
            coreR * 4.5,
            <Color>[
              const Color(0xFFF7E28B).withValues(alpha: 0.38 * alpha),
              const Color(0xFFF7E28B).withValues(alpha: 0.12 * alpha),
              const Color(0xFFF7E28B).withValues(alpha: 0),
            ],
            const <double>[0.0, 0.42, 1.0],
          ),
      );
      canvas.drawCircle(
        Offset(px, py),
        coreR,
        Paint()..color = const Color(0xFFFFF3B0).withValues(alpha: alpha),
      );
    }
  }

  void _paintLeaves(Canvas canvas, double w, double h, double t) {
    const List<Color> colors = <Color>[
      Color(0xFFD6533B),
      Color(0xFFC2402E),
      Color(0xFFE5B65B),
    ];
    final List<_ParticleSpec> specs = _seasonSpecs[CarSeason.autumn]!;
    for (int i = 0; i < specs.length; i++) {
      final _ParticleSpec s = specs[i];
      // 枫叶以滑翔为主：水平摆动幅度更大、下落更慢
      final double glide = (s.y + t * 1) % 1.0;
      final double py = (glide * 1.2 - 0.1) * h;
      final double px =
          w * (0.34 + s.x * 0.62) +
          math.sin(_twoPi * (t * s.swayCycles + s.phase)) * (w * 0.045 + 10);
      final double angle =
          math.sin(_twoPi * (t * s.spinCycles + s.phase)) * 0.9 +
          _twoPi * (t + s.phase);
      final double r = 3.4 + s.size * 2.4;

      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(angle);
      canvas.scale(1.0, 0.6 + 0.4 * math.cos(_twoPi * (t * 2 + s.phase)).abs());
      final Path leaf = Path()
        ..moveTo(0, -r)
        ..lineTo(r * 0.3, -r * 0.35)
        ..lineTo(r * 0.95, -r * 0.55)
        ..lineTo(r * 0.62, r * 0.1)
        ..lineTo(r * 0.95, r * 0.42)
        ..lineTo(r * 0.2, r * 0.42)
        ..lineTo(0, r * 0.85)
        ..lineTo(-r * 0.2, r * 0.42)
        ..lineTo(-r * 0.95, r * 0.42)
        ..lineTo(-r * 0.62, r * 0.1)
        ..lineTo(-r * 0.95, -r * 0.55)
        ..lineTo(-r * 0.3, -r * 0.35)
        ..close();
      canvas.drawPath(
        leaf,
        Paint()..color = colors[s.colorIndex].withValues(alpha: s.alpha * 0.9),
      );
      canvas.restore();
    }
  }

  void _paintGoldenDust(Canvas canvas, double w, double h, double t) {
    final List<_ParticleSpec> specs = _seasonSpecs[CarSeason.autumn]!;
    final Paint paint = Paint();
    for (int i = 0; i < specs.length; i++) {
      final _ParticleSpec s = specs[i];
      final double py = ((s.y + t) % 1.0) * h;
      final double px =
          w * (0.36 + ((s.x + 0.31) % 1.0) * 0.6) +
          math.sin(_twoPi * (t + s.phase)) * 12;
      paint.color = const Color(0xFFE8BD62).withValues(
        alpha: 0.35 + 0.35 * math.sin(_twoPi * (t * 3 + s.phase)).abs(),
      );
      canvas.drawCircle(Offset(px, py), 0.8 + s.size * 0.5, paint);
    }
  }

  void _paintSnow(Canvas canvas, double w, double h, double t) {
    final List<_ParticleSpec> specs = _seasonSpecs[CarSeason.winter]!;
    final Paint paint = Paint();
    for (int i = 0; i < specs.length; i++) {
      final _ParticleSpec s = specs[i];
      // 按索引分三层景深：远层小而慢，近层大而略快
      final int depthLayer = i % 3;
      final int fallCycles = depthLayer == 2 ? 2 : 1;
      final double progress = (s.y + t * fallCycles) % 1.0;
      final double py = (progress * 1.14 - 0.07) * h;
      final double wind = (0.04 + depthLayer * 0.025) * w * t * 2;
      final double rawX =
          w * s.x + wind + math.sin(_twoPi * (t * 2 + s.phase)) * 7.0;
      final double px = (rawX % w + w) % w;
      final double radius = switch (depthLayer) {
        0 => 0.8 + s.size * 0.5,
        1 => 1.4 + s.size * 0.8,
        _ => 2.1 + s.size * 1.1,
      };
      final double alpha = switch (depthLayer) {
        0 => 0.38,
        1 => 0.62,
        _ => 0.86,
      };
      paint.color = const Color(0xFFF2F7FC).withValues(alpha: alpha);
      canvas.drawCircle(Offset(px, py), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant SeasonOverlayPainter oldDelegate) {
    return oldDelegate.season != season || oldDelegate.animation != animation;
  }
}
