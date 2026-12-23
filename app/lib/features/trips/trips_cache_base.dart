/// 一次能耗读取的结果；[cached] 表示来自上次落库的旧数据（上游没读到）。
class TripsFetch {
  const TripsFetch({required this.data, this.cached = false});

  final Map<String, dynamic> data;
  final bool cached;
}

/// 把 SQLite / EnergyService 依赖隔在非 web 实现里的窄接口。
abstract interface class TripsCache {
  Future<TripsFetch> getDailyEnergy({required int days, required String scope});
  Future<TripsFetch> getMonthEnergy(String yearMonth);
  void dispose();
}
