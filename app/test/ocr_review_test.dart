import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/features/charges/ocr_review_sheet.dart';

Map<String, dynamic> _session({
  String id = 's1',
  String start = '2026-12-20 22:00:00',
  double kwh = 50.0,
}) {
  return <String, dynamic>{
    'sessionId': id,
    'startTime': start,
    'endTime': '2026-12-20 23:05:00',
    'durationMin': 65.0,
    'energyKwh': kwh,
    'chargeType': 'dc',
    'stationName': '极氪超充站',
  };
}

Map<String, dynamic> _draft({String start = '2026-12-20 22:03'}) {
  return <String, dynamic>{
    'amount': 66.0,
    'energyKwh': 50.0,
    'startAt': start,
    'stationName': '极氪超充站',
    'orderNoTail4': '8888',
    'confidence': 0.95,
    'imageSha8': 'abc12345',
  };
}

void main() {
  group('OcrDraft / enrichOcrDrafts', () {
    test('强匹配候选（时间差 ≤10min 且电量接近）附到草稿上，不改原始输入', () {
      final Map<String, dynamic> raw = _draft();
      final List<Map<String, dynamic>> out = enrichOcrDrafts(
        <Map<String, dynamic>>[raw],
        <Map<String, dynamic>>[_session()],
      );
      expect(raw.containsKey('candidates'), isFalse);
      expect(out.single['candidates'], hasLength(1));
      final Map<String, dynamic> c =
          (out.single['candidates'] as List).single as Map<String, dynamic>;
      expect(c['sessionId'], 's1');
      expect(c['kind'], 'strong');
      expect(out.single['needsReview'], isFalse);
      expect(out.single['reviewNote'], '');
    });

    test('weak 候选/低置信度/异常单价标 needsReview 并给出原因', () {
      final Map<String, dynamic> weak = enrichOcrDrafts(
        <Map<String, dynamic>>[
          <String, dynamic>{
            ..._draft(start: '2026-12-20 22:25'),
            'energyKwh': 30.0,
          },
        ],
        <Map<String, dynamic>>[_session()],
      ).single;
      expect((weak['candidates'] as List).single['kind'], 'weak');
      expect(weak['needsReview'], isFalse);

      final Map<String, dynamic> lowConf = enrichOcrDrafts(
        <Map<String, dynamic>>[
          <String, dynamic>{..._draft(), 'confidence': 0.55},
        ],
        <Map<String, dynamic>>[_session()],
      ).single;
      expect(lowConf['needsReview'], isTrue);
      expect(lowConf['reviewNote'], '模型置信度偏低');

      final Map<String, dynamic> badPrice = enrichOcrDrafts(
        <Map<String, dynamic>>[
          <String, dynamic>{..._draft(), 'amount': 999.0, 'energyKwh': 50.0},
        ],
        <Map<String, dynamic>>[],
      ).single;
      expect(badPrice['needsReview'], isTrue);
      expect('${badPrice['reviewNote']}', contains('单价异常'));
    });

    test('自动选中的候选在用户改电量后失效并标 needsRebind；手动选候选后不再自动清', () {
      final Map<String, dynamic> row = enrichOcrDrafts(
        <Map<String, dynamic>>[_draft()],
        <Map<String, dynamic>>[_session()],
      ).single;
      final OcrDraft auto = OcrDraft(row);
      auto.chosenSessionId = auto.candidates.first['sessionId'] as String?;
      expect(auto.chosenSessionId, 's1');
      expect(auto.userPicked, isFalse);
      auto.onFieldsEdited();
      expect(auto.chosenSessionId, isNull);
      expect(auto.needsRebind, isTrue);

      final OcrDraft manual = OcrDraft(row);
      manual.pickCandidate(manual.candidates.first);
      expect(manual.userPicked, isTrue);
      manual.onFieldsEdited();
      expect(manual.chosenSessionId, 's1');
      expect(manual.needsRebind, isFalse);
      manual.unbind();
      expect(manual.chosenSessionId, isNull);
      expect(manual.needsRebind, isFalse);
    });

    test('toPayload 去掉候选/审阅字段，保留有效金额电量时间与所选 sessionId', () {
      final Map<String, dynamic> row = enrichOcrDrafts(
        <Map<String, dynamic>>[_draft()],
        <Map<String, dynamic>>[_session()],
      ).single;
      final OcrDraft d = OcrDraft(row)
        ..chosenSessionId = 's1'
        ..energyText = '50.2'
        ..stationText = '  ';
      final Map<String, dynamic> payload = d.toPayload();
      expect(payload['amount'], 66.0);
      expect(payload['energyKwh'], 50.2);
      expect(payload['startAt'], '2026-12-20 22:03');
      expect(payload['sessionId'], 's1');
      expect(payload.containsKey('candidates'), isFalse);
      expect(payload.containsKey('needsReview'), isFalse);
      expect(payload.containsKey('reviewNote'), isFalse);
      expect(payload.containsKey('stationName'), isFalse);
      expect(payload['imageSha8'], 'abc12345');
      expect(payload['orderNoTail4'], '8888');
    });
  });

  group('OcrReviewSheet 交互', () {
    Future<List<List<Map<String, dynamic>>>> openSheet(
      WidgetTester tester, {
      required List<Map<String, dynamic>> drafts,
      required List<Map<String, dynamic>> records,
      bool isDemo = false,
      VoidCallback? onReselect,
      VoidCallback? onManual,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final List<List<Map<String, dynamic>>> commits =
          <List<Map<String, dynamic>>>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    showModalBottomSheet<String>(
                      context: context,
                      isScrollControlled: true,
                      useRootNavigator: true,
                      backgroundColor: Colors.transparent,
                      builder: (BuildContext sheetContext) => Padding(
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
                        ),
                        child: OcrReviewSheet(
                          drafts: drafts,
                          records: records,
                          recognizedAt: DateTime(2026, 12, 20, 22, 10),
                          imageSha8: 'abc12345',
                          isDemo: isDemo,
                          onCommit: (List<Map<String, dynamic>> rows) async {
                            commits.add(rows);
                            return true;
                          },
                          onReselectImage: onReselect,
                          onManualEntry: onManual,
                        ),
                      ),
                    );
                  },
                  child: const Text('打开小票'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开小票'));
      await tester.pumpAndSettle();
      expect(find.byType(OcrReviewSheet), findsOneWidget);
      return commits;
    }

    testWidgets('强匹配自动选中候选：确认补录把 sessionId 交给 onCommit 后关闭', (
      WidgetTester tester,
    ) async {
      final List<Map<String, dynamic>> rows = enrichOcrDrafts(
        <Map<String, dynamic>>[_draft()],
        <Map<String, dynamic>>[_session()],
      );
      final commits = await openSheet(
        tester,
        drafts: rows,
        records: <Map<String, dynamic>>[_session()],
      );
      expect(find.text('识别充电小票'), findsOneWidget);
      expect(find.text('已识别 1 张 · 22:10'), findsOneWidget);
      expect(find.text('对应哪次充电'), findsOneWidget);
      expect(find.textContaining('22:00 · 50.0 kWh'), findsOneWidget);
      await tester.tap(find.text('确认补录'));
      await tester.pumpAndSettle();
      expect(find.byType(OcrReviewSheet), findsNothing);
      expect(commits, hasLength(1));
      expect(commits.single.single['sessionId'], 's1');
      expect(commits.single.single['amount'], 66.0);
    });

    testWidgets('改电量后自动候选失效，警告出现；确认时只存金额、不绑流水', (WidgetTester tester) async {
      final List<Map<String, dynamic>> rows = enrichOcrDrafts(
        <Map<String, dynamic>>[_draft()],
        <Map<String, dynamic>>[_session()],
      );
      final commits = await openSheet(
        tester,
        drafts: rows,
        records: <Map<String, dynamic>>[_session()],
      );
      await tester.enterText(find.byType(TextField).at(1), '50.2');
      await tester.pump();
      expect(find.text('时间和电量改过了，这次充电需要重新选'), findsOneWidget);
      await tester.tap(find.text('确认补录'));
      await tester.pumpAndSettle();
      expect(commits.single.single.containsKey('sessionId'), isFalse);
      expect(commits.single.single['energyKwh'], 50.2);
    });

    testWidgets('没有候选流水：显示空态与重选/手写入口，仍可只保存金额', (WidgetTester tester) async {
      int reselect = 0;
      int manual = 0;
      final List<Map<String, dynamic>> rows = enrichOcrDrafts(
        <Map<String, dynamic>>[_draft(start: '2026-12-19 10:00')],
        <Map<String, dynamic>>[_session()],
      );
      final commits = await openSheet(
        tester,
        drafts: rows,
        records: <Map<String, dynamic>>[_session()],
        onReselect: () => reselect++,
        onManual: () => manual++,
      );
      expect(find.text('没匹配到充电流水'), findsOneWidget);
      expect(find.text('重选截图'), findsOneWidget);
      expect(find.text('手写录入'), findsOneWidget);
      await tester.ensureVisible(find.text('重选截图'));
      await tester.tap(find.text('重选截图'));
      await tester.pump();
      expect(reselect, 1);

      await tester.ensureVisible(find.text('仍要保存这笔金额'));
      await tester.tap(find.text('仍要保存这笔金额'));
      await tester.pump();
      await tester.tap(find.text('确认补录'));
      await tester.pumpAndSettle();
      expect(commits.single.single.containsKey('sessionId'), isFalse);
      expect(commits.single.single['amount'], 66.0);
      expect(manual, 0);
    });

    testWidgets('演示模式显示演示提示；手写录入入口可触发', (WidgetTester tester) async {
      int manual = 0;
      final List<Map<String, dynamic>> rows = enrichOcrDrafts(
        <Map<String, dynamic>>[_draft(start: '2026-12-19 10:00')],
        <Map<String, dynamic>>[],
      );
      await openSheet(
        tester,
        drafts: rows,
        records: const <Map<String, dynamic>>[],
        isDemo: true,
        onManual: () => manual++,
      );
      expect(find.textContaining('演示示例'), findsOneWidget);
      expect(find.text('演示数据：确认补录不会写入数据库，也不会请求后端。'), findsOneWidget);
      await tester.ensureVisible(find.text('手写录入'));
      await tester.tap(find.text('手写录入'));
      await tester.pump();
      expect(manual, 1);
    });
  });
}
