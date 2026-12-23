import 'package:zeekr_dash/widgets/pill.dart';

/// 数据源三态判定（照 `AppStore.swift` 的 `badgePill` 注释与 P4 计划）。
///
/// 纯函数，便于单测覆盖所有分支：判定顺序是
/// `未配置 / 用户偏好模拟` → `未登录` → `真 key 且请求成功` → `失败回落`。
/// 失败一律回落 mock 并显示「离线 · 模拟数据」；是否额外挂 StaleBanner
/// 由 AppStore 按「是否有旧缓存」单独决定，不属于胶囊的判定。
V2DataSource resolveDataSource({
  required bool configured,
  required bool preferMock,
  required bool authenticated,
  required bool requestSucceeded,
}) {
  if (!configured || preferMock) return V2DataSource.mock;
  if (!authenticated) return V2DataSource.needsLogin;
  if (requestSucceeded) return V2DataSource.live;
  return V2DataSource.offline;
}

/// 回落提示文案（`pendingDataSourceNotice` 首次回落只提示一次）。
/// 与 `AppStore.swift:436-443` 的 `fallbackNotice(reason:)` 同构：
/// 主文案 + 脱敏后的原因 + 排查指引，由 UI 弹一次并置回 null。
const String kDataSourceNotice = '连接服务端失败，已暂时切换为模拟数据，当前展示的不是真实车况。';

const String kDataSourceNoticeHint = '请检查设置中的服务端地址，或确认服务端已启动。';

String fallbackNotice(String? reason) {
  final String detail = (reason != null && reason.isNotEmpty)
      ? '\n\n$reason'
      : '';
  return '$kDataSourceNotice$detail\n\n$kDataSourceNoticeHint';
}

/// 未登录态文案（清空敏感数据后的登录墙提示）。
const String kNeedsLoginNotice = '请先登录极氪账号以查看车辆数据。';

/// 数据过期横幅文案（旧缓存 + 重试）。
/// Swift 原文（`AppStore.swift:422`）：「不要把 errorMessage 清空，它是
/// 车况页/车控页 stale 横幅的唯一数据源」。
const String kStaleNotice = '连接服务端失败，当前展示的是模拟数据';
