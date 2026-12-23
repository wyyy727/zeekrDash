import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../theme/tokens.dart';

/// 「待确认金额」：展示全部支付记录（含已绑定），支持绑定候选 / 解绑。
class PaymentsSheet extends StatefulWidget {
  const PaymentsSheet({
    super.key,
    required this.payments,
    this.isDemo = false,
    required this.onLink,
    required this.onUnlink,
  });

  final List<Map<String, dynamic>> payments;
  final bool isDemo;
  final Future<bool> Function(String paymentId, String sessionId) onLink;
  final Future<bool> Function(String paymentId) onUnlink;

  @override
  State<PaymentsSheet> createState() => _PaymentsSheetState();
}

class _PaymentsSheetState extends State<PaymentsSheet> {
  bool _busy = false;

  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    bool ok = false;
    try {
      ok = await action();
    } finally {
      if (mounted) {
        if (!ok) setState(() => _busy = false);
      }
    }
    if (ok && mounted) {
      Navigator.of(context, rootNavigator: true).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: _busy ? 0.6 : 1,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.isDemo)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '演示数据：「绑定 / 解绑」不会请求后端，也不会改动记录。',
                  style: V2Type.note11.style(color: V2Color.ocrWarnText),
                ),
              ),
            if (widget.payments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  '没有待处理的金额记录。',
                  textAlign: TextAlign.center,
                  style: V2Type.note11.style(color: V2Color.text3),
                ),
              )
            else
              for (final p in widget.payments)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PaymentCard(
                    payment: p,
                    disabled: _busy || widget.isDemo,
                    onLink: (sid) =>
                        _run(() => widget.onLink('${p['paymentId']}', sid)),
                    onUnlink: () =>
                        _run(() => widget.onUnlink('${p['paymentId']}')),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({
    required this.payment,
    required this.disabled,
    required this.onLink,
    required this.onUnlink,
  });

  final Map<String, dynamic> payment;
  final bool disabled;
  final ValueChanged<String> onLink;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final amount = v2Num(payment['amount']);
    final paidAt = v2ParseTime(payment['paidAt']);
    final matched = payment['status'] == 'matched';
    final unmatched = payment['status'] == 'unmatched';
    final candidates = payment['candidates'] is List
        ? (payment['candidates'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false)
        : const <Map<String, dynamic>>[];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Text(
                '¥${v2Fmt(amount, '%.2f')}',
                style: V2Type.amt19.style(color: V2Color.text1),
              ),
              const Spacer(),
              Text(
                paidAt == null
                    ? '时间未知'
                    : '${v2Pad2(paidAt.month)}-${v2Pad2(paidAt.day)} '
                          '${v2Time(paidAt)}',
                style: V2Type.label11.style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (matched)
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '已绑定到一次充电',
                    style: V2Type.label11.style(color: V2Color.good),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: disabled ? null : onUnlink,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      '解绑',
                      style: V2Type.label12.style(color: V2Color.bad),
                    ),
                  ),
                ),
              ],
            )
          else ...<Widget>[
            Text(
              unmatched ? '没找到对应充电' : '有多条候选',
              style: V2Type.label11.style(color: V2Color.text2),
            ),
            const SizedBox(height: 6),
            if (candidates.isEmpty)
              Text(
                '时间附近没有充电流水，可能是停车费 / 占位费，或这笔是别人付的。先留着，别删。',
                style: V2Type.label11.style(color: V2Color.text3),
              )
            else
              for (final c in candidates)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: disabled
                        ? null
                        : () => onLink('${c['sessionId'] ?? ''}'),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${v2Time(v2ParseTime(c['startTime']))} · '
                              '${v2Fixed(v2Num(c['energyKwh']), digits: 1)} 度',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V2Type.label12.style(color: V2Color.text1),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${c['kind']}' == 'strong' ? '时间与电量都吻合' : '仅时间相近',
                            style: V2Type.label11.style(color: V2Color.text3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}
