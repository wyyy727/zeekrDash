/// 充电补录账本的 App 侧接口：把 SQLite 依赖隔在非 web 实现里。
abstract interface class ChargesLedger {
  Future<Map<String, dynamic>> syncSessions();
  Future<Map<String, dynamic>> getSessions({String? yearMonth});
  Future<Map<String, dynamic>> getSessionsPage({
    String? yearMonth,
    int limit = 20,
    int offset = 0,
  });
  Future<Map<String, dynamic>> getMonths();
  Future<Map<String, dynamic>> listPayments();
  Future<Map<String, dynamic>> commitReceipts(
    List<Map<String, dynamic>> rows, {
    String imageSha8 = '',
  });
  Future<Map<String, dynamic>> addManualPayment(Map<String, dynamic> payload);
  Future<Map<String, dynamic>> linkPayment(String paymentId, String sessionId);
  Future<Map<String, dynamic>> unlinkPayment(String paymentId);
  void dispose();
}
