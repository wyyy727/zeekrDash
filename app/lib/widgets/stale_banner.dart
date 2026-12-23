// V2StaleBanner.swift → 读取失败提示条。
//
// Swift 真源关键参数：
//   HStack(alignment: .firstTextBaseline, spacing: 12)；
//   Text(text) .v2Text(.text12, color: text1) 可换行；
//   Spacer(minLength: 0)；Button("重试") .v2Text(.text12, color: bad)；
//   padding horizontal14 / vertical12；背景 tintBad、clip r16、
//   strokeBorder(bad.opacity(0.35), lineWidth: 1)；
//   .accessibilityLabel("读取失败：\(detail ?? text)")（detail 只用于朗读，
//   不替换可见 text）。
// 调用方文案示例「这一轮没读到最新车况，下面是上次读到的数据」。

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// 旧数据横幅；[detail] 仅进入朗读标签，不参与可见文案。
class V2StaleBanner extends StatelessWidget {
  const V2StaleBanner({
    super.key,
    required this.text,
    this.detail,
    required this.onRetry,
  });

  final String text;
  final String? detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '读取失败：${detail ?? text}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: V2Color.tintBad,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          border: Border.all(
            color: V2Color.bad.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        // HStack(alignment: .firstTextBaseline, spacing: 12)
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  text,
                  // .fixedSize(horizontal: false, vertical: true) → 可换行
                  style: V2Type.text12.style(color: V2Color.text1),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              button: true,
              label: '重试',
              excludeSemantics: true,
              onTap: onRetry,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRetry,
                // 裸文字只有十几像素高；补成 44×44 命中区，视觉仍只是文字。
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Text(
                      '重试',
                      style: V2Type.text12.style(color: V2Color.bad),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
