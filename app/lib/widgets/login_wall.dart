// V2LoginWall.swift → 未登录时的整卡引导。
//
// Swift 真源关键参数：
//   Image("ic-phone") 32×32、foregroundStyle(accent.opacity(0.30))；
//   标题「需要先登录极氪账号」.v2Text(.emptyTitle) + top12；
//   说明「服务端已连上（真实数据模式）。\n登录前不会请求任何车况 / 行程 / 充电接口。」
//   .v2Text(.wallDesc, color: text3)（12.5/400/18）+ 居中 + top7；
//   「去登录」白字 .v2Text(.button14)、frame(maxWidth:.infinity) 高 44、
//   accent 胶囊、top18；整卡 padding horizontal20 / vertical36 + .v2Card(padding: 0)。

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'glass_card.dart';
import 'v2_icon.dart';

/// 真实数据模式下的登录引导卡；不请求任何车况 / 行程 / 充电接口。
class V2LoginWall extends StatelessWidget {
  const V2LoginWall({super.key, required this.onGoSettings});

  final VoidCallback onGoSettings;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: EdgeInsets.zero,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              ExcludeSemantics(
                child: V2Icon.named(
                  'ic-phone',
                  size: 32,
                  color: V2Color.accent.withValues(alpha: 0.30),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '需要先登录极氪账号',
                  textAlign: TextAlign.center,
                  style: V2Type.emptyTitle.style(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  '服务端已连上（真实数据模式）。\n'
                  '登录前不会请求任何车况 / 行程 / 充电接口。',
                  textAlign: TextAlign.center,
                  style: V2Type.wallDesc.style(color: V2Color.text3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Semantics(
                  button: true,
                  label: '去登录',
                  excludeSemantics: true,
                  onTap: onGoSettings,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onGoSettings,
                    child: Container(
                      height: 44,
                      width: double.infinity,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: V2Color.accent,
                        borderRadius: BorderRadius.all(Radius.circular(999)),
                      ),
                      child: Text(
                        '去登录',
                        style: V2Type.button14.style(
                          color: const Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
