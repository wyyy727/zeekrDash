import 'session_store.dart';

/// 业务层依赖的车辆数据源抽象。
///
/// 方法集合与 `server/app/adapters/base.py` 一致，另含 Python live 客户端
/// 的能耗 / 充电流水能力，便于 P2 领域层直接接线。
abstract class ZeekrClient {
  // 认证
  Future<Map<String, dynamic>> sendSmsCode(String phone);
  Future<Map<String, dynamic>> verifySmsCode(String phone, String code);
  Future<bool> isAuthenticated();
  Future<void> logout();

  /// 是否模拟数据源（App 用于「模拟数据」胶囊；见 P4）。
  bool get isMock;

  // 车辆数据
  Future<List<Map<String, dynamic>>> listVehicles();
  Future<Map<String, dynamic>> getVehicleStatus([String? vin]);
  Future<List<Map<String, dynamic>>> getTrips({String? vin, int days = 30});
  Future<Map<String, dynamic>> getDailyEnergy({
    String? vin,
    int days = 30,
    String scope = 'window',
    String? yearMonth,
    int? startMs,
    int? endMs,
  });
  Future<Map<String, dynamic>> getMonthEnergy(String yearMonth, {String? vin});
  Future<Map<String, dynamic>> getEnergyMonths({String? vin});
  Future<List<Map<String, dynamic>>> getEnergyTrend({
    String? vin,
    int days = 30,
  });

  // 充电流水
  Future<List<Map<String, dynamic>>> getChargeSessions({String? vin});

  // 附近充电站（极氪气泡：只返回附近站与空枪，金额/名称为模拟源附加）
  Future<List<Map<String, dynamic>>> getNearbyStations(
    double lat,
    double lng, {
    int zoom = 13,
  });

  // 能力集
  Future<Map<String, dynamic>> getCapabilities({String? vin});

  // 车辆出厂配置（只读 mp-order getConfigByVin：productList 外观/轮毂代码 + 中文配置项）
  // 不传 vins 时按 [vin] 或当前 active_vin 查询单车。
  Future<List<Map<String, dynamic>>> getVehicleConfigByVin({
    String? vin,
    List<String>? vins,
  });

  // 车控
  Future<Map<String, dynamic>> sendCommand(
    String command, {
    Map<String, dynamic>? params,
    String? vin,
  });
  Future<Map<String, dynamic>> getCommandResult(
    String commandId, {
    String? vin,
  });

  Future<void> close();
}

/// 供上层注入的会话存储；App 用 flutter_secure_storage 实现 [SessionStore]。
typedef SessionStoreProvider = SessionStore;
