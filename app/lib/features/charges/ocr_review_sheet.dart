import 'package:material_ui/material_ui.dart';
import 'package:zeekr_core/app_state.dart' show candidateMatches, sanityCheck;

import '../../shared/formatters.dart';
import '../../theme/tokens.dart';
import '../../widgets/date_time_picker.dart';
import '../../widgets/v2_icon.dart';

/// 单张 OCR 小票的可编辑草稿（确认时才组装提交行）。
class OcrDraft {
  OcrDraft(Map<String, dynamic> source)
    : source = Map<String, dynamic>.from(source),
      amountText = _numText(source['amount'], 2),
      energyText = _numText(source['energyKwh'], 1),
      startText = source['startAt'] == null ? '' : '${source['startAt']}',
      stationText = source['stationName'] == null
          ? ''
          : '${source['stationName']}';

  final Map<String, dynamic> source;
  String amountText;
  String energyText;
  String startText;
  String stationText;
  String? chosenSessionId;
  bool userPicked = false;
  bool needsRebind = false;

  static String _numText(Object? value, int digits) {
    final v = v2Num(value);
    return v == null ? '' : v.toStringAsFixed(digits);
  }

  List<Map<String, dynamic>> get candidates {
    final raw = source['candidates'];
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  double? get amount => double.tryParse(amountText.trim());
  double? get energyKwh => double.tryParse(energyText.trim());
  bool get valid => amount != null && amount! > 0;
  bool get needsReview => source['needsReview'] == true;
  String get reviewNote => '${source['reviewNote'] ?? ''}';
  double get confidence => v2Num(source['confidence']) ?? 0;
  String get stationLabel {
    final t = stationText.trim();
    return t.isEmpty ? '未识别到站点' : t;
  }

  /// 用户改了时间/电量后，自动选的候选失效，需要重新选。
  void onFieldsEdited() {
    if (chosenSessionId != null && !userPicked) {
      chosenSessionId = null;
      needsRebind = true;
    }
  }

  void pickCandidate(Map<String, dynamic> candidate) {
    chosenSessionId = candidate['sessionId'] as String?;
    userPicked = true;
    needsRebind = false;
  }

  void unbind() {
    chosenSessionId = null;
    userPicked = true;
    needsRebind = false;
  }

  Map<String, dynamic> toPayload() {
    final out = Map<String, dynamic>.from(source);
    out.remove('sessionId');
    out.remove('candidates');
    out.remove('needsReview');
    out.remove('reviewNote');
    out['amount'] = amount;
    if (energyKwh != null) {
      out['energyKwh'] = energyKwh;
    } else {
      out.remove('energyKwh');
    }
    if (startText.trim().isNotEmpty) {
      out['startAt'] = startText.trim();
    } else {
      out.remove('startAt');
    }
    if (stationText.trim().isNotEmpty) {
      out['stationName'] = stationText.trim();
    } else {
      out.remove('stationName');
    }
    if (chosenSessionId != null) out['sessionId'] = chosenSessionId;
    return out;
  }
}

/// 给识别行挂上候选流水与提示。
List<Map<String, dynamic>> enrichOcrDrafts(
  List<Map<String, dynamic>> drafts,
  List<Map<String, dynamic>> sessions,
) {
  final out = <Map<String, dynamic>>[];
  for (final raw in drafts) {
    final row = Map<String, dynamic>.from(raw);
    final paidAt = row['startAt'] ?? row['paidAt'];
    final body = <String, dynamic>{
      if (row['energyKwh'] != null) 'energyKwh': row['energyKwh'],
    };
    if (paidAt != null) body['paidAt'] = paidAt;
    row['candidates'] = candidateMatches(body, sessions);
    final s = sanityCheck(row);
    row['needsReview'] = !s.$1;
    row['reviewNote'] = s.$2;
    out.add(row);
  }
  return out;
}

class OcrReviewSheet extends StatefulWidget {
  const OcrReviewSheet({
    super.key,
    required this.drafts,
    required this.records,
    required this.recognizedAt,
    this.imageSha8 = '',
    this.isDemo = false,
    required this.onCommit,
    this.onReselectImage,
    this.onManualEntry,
  });

  final List<Map<String, dynamic>> drafts;
  final List<Map<String, dynamic>> records;
  final DateTime recognizedAt;
  final String imageSha8;
  final bool isDemo;
  final Future<bool> Function(List<Map<String, dynamic>> rows) onCommit;
  final VoidCallback? onReselectImage;
  final VoidCallback? onManualEntry;

  @override
  State<OcrReviewSheet> createState() => _OcrReviewSheetState();
}

class _OcrReviewSheetState extends State<OcrReviewSheet> {
  late final List<OcrDraft> _drafts;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _drafts = widget.drafts.map((e) {
      final d = OcrDraft(e);
      final list = d.candidates;
      if (list.isNotEmpty) {
        d.chosenSessionId = list.first['sessionId'] as String?;
      }
      return d;
    }).toList();
  }

  Future<void> _confirm() async {
    if (_saving) return;
    final valid = _drafts.where((d) => d.valid).toList();
    if (valid.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final rows = valid.map((d) => d.toPayload()).toList();
    try {
      final ok = await widget.onCommit(rows);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context, rootNavigator: true).pop('committed');
      } else {
        setState(() {
          _saving = false;
          _error = '保存失败，请稍后再试';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '保存失败，请稍后再试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final validCount = _drafts.where((d) => d.valid).length;
    final recognizedAt = widget.recognizedAt;
    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '识别充电小票',
                      textAlign: TextAlign.center,
                      style: V2Type.ocrTitle16.style(color: V2Color.text1),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.isDemo ? '演示示例' : '已识别 ${_drafts.length} 张'}'
                      ' · ${v2Time(recognizedAt)}',
                      textAlign: TextAlign.center,
                      style: V2Type.ocrSub12.style(color: V2Color.text3),
                    ),
                    const SizedBox(height: 12),
                    if (widget.isDemo)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '演示数据：确认补录不会写入数据库，也不会请求后端。',
                          style: V2Type.ocrSub12.style(
                            color: V2Color.ocrWarnText,
                          ),
                        ),
                      ),
                    for (var i = 0; i < _drafts.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: i == _drafts.length - 1 ? 4 : 12,
                        ),
                        child: _OcrRowEditor(
                          key: ValueKey<String>('ocr-row-$i'),
                          draft: _drafts[i],
                          records: widget.records,
                          onReselectImage: widget.onReselectImage,
                          onManualEntry: widget.onManualEntry,
                          onChanged: () => setState(() {}),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                10 + MediaQuery.paddingOf(context).bottom,
              ),
              color: Colors.white,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        _error!,
                        style: V2Type.ocrSub12.style(color: V2Color.bad),
                      ),
                    ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _FooterButton(
                          label: '取消',
                          primary: false,
                          onTap: _saving
                              ? null
                              : () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).pop('cancel'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _FooterButton(
                          label: _saving ? '补录中…' : '确认补录',
                          primary: true,
                          onTap: _saving || validCount == 0 ? null : _confirm,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterButton extends StatelessWidget {
  const _FooterButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? V2Color.accent : V2Color.chipFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: V2Type.ocrPrimary15.style(
              color: primary ? Colors.white : V2Color.text1,
            ),
          ),
        ),
      ),
    );
  }
}

class _WarnMark extends StatelessWidget {
  const _WarnMark({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 13,
      height: 13,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: const Text(
        '!',
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 9,
          height: 1,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _OcrRowEditor extends StatefulWidget {
  const _OcrRowEditor({
    super.key,
    required this.draft,
    required this.records,
    this.onReselectImage,
    this.onManualEntry,
    required this.onChanged,
  });

  final OcrDraft draft;
  final List<Map<String, dynamic>> records;
  final VoidCallback? onReselectImage;
  final VoidCallback? onManualEntry;
  final VoidCallback onChanged;

  @override
  State<_OcrRowEditor> createState() => _OcrRowEditorState();
}

class _OcrRowEditorState extends State<_OcrRowEditor> {
  late final TextEditingController _amount;
  late final TextEditingController _energy;
  late final TextEditingController _station;

  OcrDraft get d => widget.draft;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: d.amountText);
    _energy = TextEditingController(text: d.energyText);
    _station = TextEditingController(text: d.stationText);
  }

  @override
  void dispose() {
    _amount.dispose();
    _energy.dispose();
    _station.dispose();
    super.dispose();
  }

  String _normStation(String? raw) {
    var t = (raw ?? '').replaceAll(RegExp(r'[\s\(\)（）·,，.。\-_]'), '');
    final suffix = RegExp(r'(电动汽车充电站|超级充电站|充电站|充电桩|超充站|极充站)$');
    return t.replaceFirst(suffix, '');
  }

  bool _duplicate(OcrDraft draft, Map<String, dynamic> candidate) {
    final sid = candidate['sessionId'];
    final amount = draft.amount;
    if (sid == null || amount == null) return false;
    for (final r in widget.records) {
      if (r['sessionId'] != sid) continue;
      final existing = v2Num(r['amount']);
      if (existing == null) continue;
      if ('${r['amountSource'] ?? ''}' == 'estimate') continue;
      if ((existing - amount).abs() > 0.005) continue;
      return _normStation('${r['stationName'] ?? ''}') ==
          _normStation(draft.stationText);
    }
    return false;
  }

  String _dayDiff(Map<String, dynamic> candidate) {
    final target = v2ParseTime(candidate['startTime']);
    final bill = v2ParseTime(d.startText);
    if (target == null || bill == null) return '日期未知';
    final a = DateTime(target.year, target.month, target.day);
    final b = DateTime(bill.year, bill.month, bill.day);
    final days = a.difference(b).inDays.abs();
    return days == 0 ? '同一天' : '差 $days 天';
  }

  String _hm(Object? raw) {
    final t = v2ParseTime(raw);
    return t == null ? '--:--' : v2Time(t);
  }

  Future<void> _pickStart() async {
    final current = v2ParseTime(d.startText);
    final initial = current == null
        ? ''
        : '${current.year}-${v2Pad2(current.month)}-${v2Pad2(current.day)} '
              '${v2Time(current)}';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C1B2233),
      builder: (ctx) => V2DateTimePickerSheet(
        title: '选择充电时间',
        initialText: initial,
        onCancel: () => Navigator.of(ctx).pop(),
        onDone: (value) {
          Navigator.of(ctx).pop();
          d.startText = value;
          d.onFieldsEdited();
          widget.onChanged();
        },
      ),
    );
  }

  InputDecoration _deco({String? hint, String? suffix, EdgeInsets? pad}) {
    return InputDecoration(
      isDense: true,
      contentPadding: pad ?? const EdgeInsets.fromLTRB(10, 10, 10, 10),
      border: InputBorder.none,
      hintText: hint,
      hintStyle: V2Type.ocrInput14.style(color: V2Color.text3),
      suffixText: suffix,
      suffixStyle: V2Type.ocrUnit12.style(color: V2Color.text3),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valid = d.valid;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _Labeled(
                  label: '金额',
                  right: d.confidence > 0
                      ? _ConfidenceChip(confidence: d.confidence)
                      : null,
                  child: _FieldBox(
                    child: TextField(
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (v) {
                        d.amountText = v;
                        widget.onChanged();
                      },
                      style: V2Type.ocrInput14.style(color: V2Color.text1),
                      decoration: _deco(
                        hint: '0.00',
                        suffix: '元',
                        pad: const EdgeInsets.fromLTRB(10, 10, 28, 10),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Labeled(
                  label: '充电量',
                  child: _FieldBox(
                    child: TextField(
                      controller: _energy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (v) {
                        d.energyText = v;
                        d.onFieldsEdited();
                        widget.onChanged();
                      },
                      style: V2Type.ocrInput14.style(color: V2Color.text1),
                      decoration: _deco(
                        hint: '0.0',
                        suffix: 'kWh',
                        pad: const EdgeInsets.fromLTRB(10, 10, 34, 10),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!valid)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(
                children: <Widget>[
                  const _WarnMark(color: V2Color.bad),
                  const SizedBox(width: 4),
                  Text(
                    '金额没有识别出来，请手动补上',
                    style: V2Type.ocrWarn115.style(color: V2Color.bad),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          _Labeled(
            label: '充电时间',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickStart,
              child: _FieldBox(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          d.startText.trim().isEmpty
                              ? '未识别到时间，点此选择'
                              : d.startText.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V2Type.ocrInput14.style(
                            color: d.startText.trim().isEmpty
                                ? V2Color.text3
                                : V2Color.text1,
                          ),
                        ),
                      ),
                    ),
                    V2Icon.named('ic-clock', size: 16, color: V2Color.text3),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _Labeled(
            label: '充电站',
            child: _FieldBox(
              child: TextField(
                controller: _station,
                onChanged: (v) {
                  d.stationText = v;
                  widget.onChanged();
                },
                style: V2Type.ocrStation13.style(color: V2Color.text1),
                decoration: _deco(hint: '未识别到站点'),
              ),
            ),
          ),
          if (d.needsReview)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: _WarnMark(color: V2Color.ocrWarnText),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      d.reviewNote.isEmpty ? '识别结果请你核对一下' : d.reviewNote,
                      style: V2Type.ocrWarn115.style(
                        color: V2Color.ocrWarnText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (d.needsRebind)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '时间和电量改过了，这次充电需要重新选',
                style: V2Type.ocrWarn115.style(color: V2Color.ocrWarnText),
              ),
            ),
          const SizedBox(height: 12),
          Text('对应哪次充电', style: V2Type.note11.style(color: V2Color.text3)),
          const SizedBox(height: 4),
          if (d.candidates.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Column(
                children: <Widget>[
                  Text(
                    '没匹配到充电流水',
                    textAlign: TextAlign.center,
                    style: V2Type.nocandT14.style(color: V2Color.text1),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '可以先记下金额放进「待确认」，之后再指定属于哪次充电。',
                    textAlign: TextAlign.center,
                    style: V2Type.ocrSub12.style(color: V2Color.text3),
                  ),
                  if (widget.onReselectImage != null ||
                      widget.onManualEntry != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        if (widget.onReselectImage != null)
                          _ActionButton(
                            label: '重选截图',
                            onTap: widget.onReselectImage!,
                          ),
                        if (widget.onManualEntry != null)
                          _ActionButton(
                            label: '手写录入',
                            onTap: widget.onManualEntry!,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            )
          else
            for (final c in d.candidates)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _CandidateButton(
                  line:
                      '${_hm(c['startTime'])} · '
                      '${v2Fixed(v2Num(c['energyKwh']), digits: 1)} kWh',
                  trailing: _dayDiff(c),
                  selected: d.chosenSessionId == c['sessionId'],
                  duplicate: _duplicate(d, c),
                  onTap: () {
                    d.pickCandidate(c);
                    widget.onChanged();
                  },
                ),
              ),
          const SizedBox(height: 6),
          _CandidateButton(
            line: d.candidates.isEmpty ? '仍要保存这笔金额' : '暂不绑定（放进待确认）',
            trailing: '',
            selected: d.candidates.isNotEmpty && d.chosenSessionId == null,
            duplicate: false,
            onTap: () {
              d.unbind();
              widget.onChanged();
            },
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: V2Color.chipFill,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label, style: V2Type.ocrAct14.style(color: V2Color.accent)),
      ),
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child, this.right});
  final String label;
  final Widget child;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Row(
            children: <Widget>[
              Text(
                label,
                style: V2Type.ocrLabel105.style(color: V2Color.text3),
              ),
              const Spacer(),
              ?right,
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: V2Color.inputFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: child,
    );
  }
}

class _ConfidenceChip extends StatelessWidget {
  const _ConfidenceChip({required this.confidence});
  final double confidence;

  @override
  Widget build(BuildContext context) {
    final pct = confidence <= 1
        ? (confidence * 100).round()
        : confidence.round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: V2Color.confFill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$pct%',
        style: V2Type.ocrConf11.style(color: V2Color.confText),
      ),
    );
  }
}

class _CandidateButton extends StatelessWidget {
  const _CandidateButton({
    required this.line,
    required this.trailing,
    required this.selected,
    required this.duplicate,
    required this.onTap,
  });

  final String line;
  final String trailing;
  final bool selected;
  final bool duplicate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: selected ? V2Color.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (selected ? V2Type.ocrCandOn : V2Type.ocrCand).style(
                  color: selected ? Colors.white : V2Color.text1,
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (duplicate)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.92)
                      : V2Color.tintGood,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '已补录',
                  style: V2Type.dupBadge.style(color: V2Color.good),
                ),
              ),
            if (selected)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  '✓',
                  style: V2Type.ocrCandOn.style(color: Colors.white),
                ),
              )
            else if (trailing.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  trailing,
                  style: V2Type.ocrSide.style(color: V2Color.text3),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
