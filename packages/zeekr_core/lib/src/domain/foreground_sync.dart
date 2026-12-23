import '../privacy/redact.dart';
import 'energy.dart';
import 'trips.dart';

/// 前台回补（替代旧 scheduler / 6h 保底）：App 回到前台或用户下拉刷新时调用。
///
/// 不做后台常驻、不做定时器；两项各自失败互不影响，错误文本先脱敏。
/// - 行程：最近 [tripsDays] 天，强制回源，落库幂等；
/// - 电耗：最近 [energyDays] 天，拆成 ≤31 天一批回补，落库幂等。
class ForegroundSync {
  ForegroundSync({required this.trips, required this.energy});

  final TripsService trips;
  final EnergyService energy;

  static const tripsDays = 7;
  static const energyDays = 60;

  Future<Map<String, dynamic>> refresh({String? vin}) async {
    Map<String, dynamic> tripsResult;
    try {
      final r = await trips.getTrips(days: tripsDays, vin: vin, force: true);
      final rows = r['data'];
      tripsResult = <String, dynamic>{
        'ok': true,
        'count': rows is List ? rows.length : 0,
        'cached': r['cached'] == true,
        'stale': r['stale'] == true,
      };
    } catch (e) {
      tripsResult = <String, dynamic>{'ok': false, 'error': redactText('$e')};
    }
    Map<String, dynamic> energyResult;
    try {
      final r = await energy.syncEnergyWindow(days: energyDays, vin: vin);
      energyResult = <String, dynamic>{'ok': true, ...r};
    } catch (e) {
      energyResult = <String, dynamic>{'ok': false, 'error': redactText('$e')};
    }
    return <String, dynamic>{'trips': tripsResult, 'energy': energyResult};
  }
}
