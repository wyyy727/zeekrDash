import 'package:flutter/widgets.dart' show AppLifecycleState;

/// 轮询策略（与旧版一致：前台 300s 空闲 / 60s 充电中，进后台停，
/// 回前台立即刷新）。纯逻辑，不持有 Timer，便于单测。
abstract final class PollPolicy {
  static const int idleSeconds = 300;
  static const int chargingSeconds = 60;

  /// 轮询间隔；充电中优先，未充电用空闲值。
  static Duration interval({
    required bool isCharging,
    int idle = idleSeconds,
    int charging = chargingSeconds,
  }) => Duration(seconds: isCharging ? charging : idle);

  /// 是否允许定时器运行：只有 `resumed` 才算前台。
  static bool shouldRun(AppLifecycleState state) =>
      state == AppLifecycleState.resumed;

  /// 只有真正从后台（paused / hidden）回到前台才补刷一次；
  /// `inactive`（下拉通知中心 / 来电 / 解锁）不算，与
  /// `AppStore.swift:452-479` 的 `appDidBecomeActive(fromBackground:)` 一致。
  static bool shouldRefreshImmediately(
    AppLifecycleState previous,
    AppLifecycleState next, {
    bool fromBackground = false,
  }) =>
      next == AppLifecycleState.resumed &&
      (fromBackground ||
          previous == AppLifecycleState.paused ||
          previous == AppLifecycleState.hidden);
}
