/// 极氪国区网关路径与错误码常量。
///
/// 来源：`server/app/adapters/live_client.py`（逐条抄录，不凭记忆）。
class Endpoints {
  Endpoints._();

  // GW1（短信验证码 / 手机号登录 / 附近站气泡）
  static const String gw1SmsAuthCode =
      '/zeekrlife-app-user/v1/user/pub/sms/authCode';
  static const String gw1LoginMobile =
      '/zeekrlife-app-user/v1/user/pub/login/mobile';
  static const String gw1NearbyStations =
      '/zeekrlife-bbs-theme/v1/discovery/pub/bubble/charge/getListV2';
  // 车辆出厂配置（productList 含车漆/轮毂代码，附中文 configPropertyList）
  static const String gw1GetConfigByVin =
      '/zeekrlife-mp-order/v1/order/getConfigByVin';

  // GW2（历史回退分支；官方 5.1.3 远控已无 telematics PUT 回退）
  static const String gw2GetTokenByCode = '/app/login/v1/getTokenByCode';

  // GW3
  static const String gw3Login = '/ms-user-auth/v1.0/auth/login';
  static const String gw3VehicleListV3 =
      '/ms-app-bff/api/v3.0/veh/vehicle-list';
  static const String gw3VehicleListV4 =
      '/ms-app-bff/api/v4.0/veh/vehicle-list';
  static const String gw3StatusLatestV1 =
      '/ms-vehicle-status/api/v1.0/vehicle/status/latest';
  static const String gw3StatusLatestV2 =
      '/ms-vehicle-status/api/v2.0/vehicle/status/latest';
  static const String gw3Trips =
      '/ms-vehicle-trail/api/v1.0/journalLog/trip/listForPage';
  static const String gw3DailyStatistics =
      '/journey-statistics-service/api/v2.0/h5/getDailyStatisticsInfo';
  static const String gw3MonthlyStatistics =
      '/journey-statistics-service/api/v2.0/h5/getMonthlyStatisticsInfo';
  static const String gw3MileageBaseInfo =
      '/journey-statistics-service/api/v2.0/h5/mileageBaseInfo';
  static const String gw3ChargeLog =
      '/ms-charge-manage/api/v2.0/charge/log/queryGroupMouth';
  static const String gw3RemoteControl =
      '/ms-remote-control/api/v1.0/remoteControl/control';
  static const String gw3QueryProcessResult =
      '/ms-remote-control/api/v1.0/remoteControl/queryProcessResult';
  static const String gw3ChargeControl =
      '/ms-charge-manage/api/v1.0/charge/control';
  static const String gw3VehicleCapability =
      '/ms-vehicle-capability-set/api/app/v1/vehicle/capability/available';
  static const String gw3VehicleDetail =
      '/ms-vehicle-account/api/v1.0/vehicle-detail';
  static const String gw3Permissions = '/ms-app-bff/api/1.0/permissions';
  static const String gw3ChargingPlan =
      '/ms-charge-manage/api/v1.0/charge/getChargingPlanNew';
  static const String gw3ChargeLogTenantHeader = 'X-TENANT-ID';
  static const String gw3ChargeLogBrandHeader = 'X-VEHICLE-BRAND';
  static const String gw3ChargeLogTenant = 'ZEEKR';
  static const String gw3ChargeLogBrand = 'ZEEKR';
}

/// 网关业务错误码。
class GatewayErrorCodes {
  GatewayErrorCodes._();

  static const String loggedInElsewhere = '079021';
  static const String unauthorized = '079001';
  static const String signatureOrVin = '079025';
  static const Set<String> known = {
    loggedInElsewhere,
    unauthorized,
    signatureOrVin,
  };
}

class TencentMapEndpoints {
  TencentMapEndpoints._();

  static const String geocoder = 'https://apis.map.qq.com/ws/geocoder/v1/';
  static const String staticMap = 'https://apis.map.qq.com/ws/staticmap/v2/';
  static const String weather = 'https://apis.map.qq.com/ws/weather/v1/';
}

class HaohanEndpoints {
  HaohanEndpoints._();

  static const String stationDetail = '/haohan-charge/find/station/detail';
  static const String stationDynamic = '/haohan-charge/find/station/dynamic';
  static const String successCode = '0000';
}
