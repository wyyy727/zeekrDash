import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'config/app_config.dart';

/// P0 空壳页：Web 预览一律 mock；非 Web 只有配置了极氪密钥才离开 mock。
/// 真正的真车链路从 P1/P4 起才接入。
///
/// P0.5 起 [ZeekrDashApp] 的首页换成静态视觉 Spike；这个空壳页保留下来，
/// 供 P0 的构建注入 / mock 判定回归测试使用，不再承担首屏展示。
class P0Shell extends StatelessWidget {
  const P0Shell({super.key, required this.config});

  final AppConfig config;

  /// 是否走 mock / 演示数据。
  ///
  /// Web 预览只允许 mock（避免把真密钥带进 Web 产物、也避开 CORS）；
  /// 未配置密钥（[AppConfig.isConfigured] 为 false）同样走 mock。
  bool get usesMockData => kIsWeb || !config.isConfigured;

  @override
  Widget build(BuildContext context) {
    final bool mock = usesMockData;
    final List<String> missing = config.missingKeys();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    '极氪看板',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1A1D26),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'v3 脚手架 · P0',
                    style: TextStyle(fontSize: 14, color: Color(0xFF6E7686)),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    key: const ValueKey<String>('data-source-pill'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: mock
                          ? const Color(0xFFFEF3E2)
                          : const Color(0xFFEEF0F8),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      mock ? '模拟数据' : '已配置密钥',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: mock
                            ? const Color(0xFF8A5A12)
                            : const Color(0xFF5E6775),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    mock
                        ? (missing.isEmpty
                              ? 'Web 预览仅使用演示数据'
                              : '缺少 ${missing.length} 项极氪配置，使用演示数据')
                        : '真车链路待 P1 接入',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF6E7686),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
