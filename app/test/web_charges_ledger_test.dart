import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_core/app_state.dart' show MockZeekrClient;
import 'package:zeekr_dash/features/charges/charges_ledger_stub.dart';

void main() {
  test('web 充电账本用真实接口流水做月度汇总、分页与金额补录', () async {
    final now = DateTime(2026, 12, 23, 22, 0);
    final client = MockZeekrClient(clock: () => now);
    final ledger = await openChargesLedger(client);
    expect(ledger, isNotNull);

    final sync = await ledger!.syncSessions();
    final syncData = sync['data'] as Map<String, dynamic>;
    expect(syncData['fetched'], greaterThan(0));
    expect(syncData['persisted'], isFalse);

    final months = await ledger.getMonths();
    final monthsData = months['data'] as Map<String, dynamic>;
    expect(monthsData['hasData'], isTrue);
    expect((monthsData['months'] as List).first['yearMonth'], 'currentMonth');

    final page = await ledger.getSessionsPage(
      yearMonth: 'currentMonth',
      limit: 1,
    );
    final pageData = page['data'] as Map<String, dynamic>;
    expect(pageData['totalCount'], greaterThan(0));
    expect((pageData['records'] as List).length, 1);
    expect(pageData['totalKwh'], isA<double>());
    final first = (pageData['records'] as List).first as Map<String, dynamic>;
    expect(first['chargeTypeName'], isNotEmpty);

    final add = await ledger.addManualPayment(<String, dynamic>{
      'amount': 88.5,
      'paidAt': '2020-01-01 01:00',
      'stationName': '测试站',
    });
    expect((add['data'] as Map<String, dynamic>)['inserted'], 1);
    final payments = await ledger.listPayments();
    final pay =
        ((payments['data'] as Map<String, dynamic>)['payments'] as List).first
            as Map<String, dynamic>;
    expect(pay['status'], 'unmatched');

    await ledger.linkPayment(
      pay['paymentId'] as String,
      first['sessionId'] as String,
    );
    final afterLink = await ledger.getSessionsPage(yearMonth: 'currentMonth');
    expect(
      (afterLink['data'] as Map<String, dynamic>)['amountTotal'],
      closeTo(88.5, 0.001),
    );
    final linkedPayments = await ledger.listPayments();
    expect(
      ((linkedPayments['data'] as Map<String, dynamic>)['payments'] as List)
          .first['status'],
      'matched',
    );

    await ledger.unlinkPayment(pay['paymentId'] as String);
    final afterUnlink = await ledger.getSessionsPage(yearMonth: 'currentMonth');
    expect(
      (afterUnlink['data'] as Map<String, dynamic>)['amountTotal'],
      isNull,
    );

    final rows = <Map<String, dynamic>>[
      <String, dynamic>{
        'amount': 12.3,
        'startAt': '2020-02-02 02:00',
        'orderNoTail4': '1234',
      },
    ];
    final firstCommit = await ledger.commitReceipts(
      rows,
      imageSha8: 'abcd1234',
    );
    expect((firstCommit['data'] as Map<String, dynamic>)['inserted'], 1);
    final secondCommit = await ledger.commitReceipts(
      rows,
      imageSha8: 'abcd1234',
    );
    expect((secondCommit['data'] as Map<String, dynamic>)['inserted'], 0);
    expect((secondCommit['data'] as Map<String, dynamic>)['skipped'], 1);
    ledger.dispose();
  });
}
