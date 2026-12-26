import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// 手机端单次定位失败原因（用于附近充电站「重新定位」降级提示，不含坐标细节）。
enum PhoneLocationFailure {
  denied,
  deniedForever,
  serviceDisabled,
  timeout,
  failed,
}

/// 一次手机定位结果：成功时带 [lat]/[lng]，失败时带 [failure]。
class PhoneLocationResult {
  const PhoneLocationResult.success(this.lat, this.lng) : failure = null;

  const PhoneLocationResult.failure(this.failure) : lat = null, lng = null;

  final double? lat;
  final double? lng;
  final PhoneLocationFailure? failure;

  bool get isSuccess => failure == null && lat != null && lng != null;

  /// 面向用户的简短原因（不暴露经纬度）。
  String get message => switch (failure) {
    PhoneLocationFailure.denied => '手机定位权限未授权',
    PhoneLocationFailure.deniedForever => '手机定位权限已被拒绝，请在系统设置中开启',
    PhoneLocationFailure.serviceDisabled => '手机定位服务未开启',
    PhoneLocationFailure.timeout => '手机定位超时',
    PhoneLocationFailure.failed || null => '手机定位失败',
  };
}

typedef PhoneLocationLoader = Future<PhoneLocationResult> Function();

/// 默认手机单次定位实现：百米级精度（`medium` 对应均衡功耗）+ 15 秒超时。
///
/// 只在用户主动点「重新定位」时调用；平时刷新/启动不调用，不弹系统权限框。
/// 所有平台异常（含测试环境无插件通道的 MissingPluginException）都在内部收敛为
/// [PhoneLocationResult.failure]，绝不向上抛出。
Future<PhoneLocationResult> loadPhoneLocationOnce() async {
  try {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const PhoneLocationResult.failure(
        PhoneLocationFailure.serviceDisabled,
      );
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return const PhoneLocationResult.failure(
        PhoneLocationFailure.deniedForever,
      );
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return const PhoneLocationResult.failure(PhoneLocationFailure.denied);
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return PhoneLocationResult.success(position.latitude, position.longitude);
  } on TimeoutException {
    return const PhoneLocationResult.failure(PhoneLocationFailure.timeout);
  } on PermissionDeniedException {
    return const PhoneLocationResult.failure(PhoneLocationFailure.denied);
  } on LocationServiceDisabledException {
    return const PhoneLocationResult.failure(
      PhoneLocationFailure.serviceDisabled,
    );
  } catch (_) {
    return const PhoneLocationResult.failure(PhoneLocationFailure.failed);
  }
}
