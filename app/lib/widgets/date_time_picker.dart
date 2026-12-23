// V2DateTimePicker.swift → 本地时间文本解析 + 自绘「年 / 月 / 日 / 时 / 分」五列滚轮。
//
// Swift 真源关键参数：
//   V2DateTimeText.text(_:) → "yyyy-MM-dd HH:mm"，en_US_POSIX + .current 时区（不换算）；
//   date(from:) 8 种格式，含 "/" 时再试把 "/" 换成 "-"；
//   pastYears=4（今年往回 5 年）、rowHeight=44、wheelHeight=220（5 行）、
//   columnTitles=["年","月","日","时","分"]；
//   选中衬底 auraViolet@.22 + accent@.20 1px 描边 r14 高 40、horizontal 12；
//   选中数字 19/semiBold/accent、未选 16/regular/text3、monospacedDigit；
//   mask LinearGradient clear@0 / black@.18 / black@.82 / clear@1；
//   header「取消」label12/text3、标题 title14、「完成」title14/accent，各 44 高；
//   自裁顶部 r24、白.62 底、.presentationDetents([.height(352)])；
//   点某一行也能选中；月份切换时把日收敛到当月最大天数；sensoryFeedback 明确不要。

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

/// 本地时间文本 ↔ [DateTime]，对应 Swift 的 `enum V2DateTimeText`。
abstract final class V2DateTimeText {
  /// `yyyy-MM-dd HH:mm`，本地时区、不做任何换算。
  static String text(DateTime date) {
    // DateTime.now() 与解析结果都是 local，直接取分量即可。
    return '${date.year.toString().padLeft(4, '0')}-'
        '${_pad2(date.month)}-'
        '${_pad2(date.day)} '
        '${_pad2(date.hour)}:${_pad2(date.minute)}';
  }

  /// 解析后端 / OCR 可能给出的各种写法；解析不出来返回 null。
  static DateTime? dateFrom(String text) {
    final String raw = text.trim();
    if (raw.isEmpty) {
      return null;
    }
    final List<String> variants = <String>[raw];
    if (raw.contains('/')) {
      variants.add(raw.replaceAll('/', '-'));
    }
    for (final String variant in variants) {
      for (final _V2DateFormat format in _formats) {
        final DateTime? parsed = _parse(variant, format);
        if (parsed != null) {
          return parsed;
        }
      }
    }
    return null;
  }

  /// Swift 的 8 个 `DateFormatter.dateFormat` 字符串（顺序一致）。
  static final List<_V2DateFormat> _formats = <_V2DateFormat>[
    _V2DateFormat(
      'yyyy-MM-dd HH:mm:ss',
      RegExp(
        r'^(?<y>\d{4})-(?<M>\d{2})-(?<d>\d{2}) (?<H>\d{2}):(?<m>\d{2}):(?<s>\d{2})$',
      ),
      hasTime: true,
      hasSeconds: true,
    ),
    _V2DateFormat(
      'yyyy-MM-dd HH:mm',
      RegExp(r'^(?<y>\d{4})-(?<M>\d{2})-(?<d>\d{2}) (?<H>\d{2}):(?<m>\d{2})$'),
      hasTime: true,
      hasSeconds: false,
    ),
    _V2DateFormat(
      "yyyy-MM-dd'T'HH:mm:ss",
      RegExp(
        r"^(?<y>\d{4})-(?<M>\d{2})-(?<d>\d{2})T(?<H>\d{2}):(?<m>\d{2}):(?<s>\d{2})$",
      ),
      hasTime: true,
      hasSeconds: true,
    ),
    _V2DateFormat(
      "yyyy-MM-dd'T'HH:mm",
      RegExp(r"^(?<y>\d{4})-(?<M>\d{2})-(?<d>\d{2})T(?<H>\d{2}):(?<m>\d{2})$"),
      hasTime: true,
      hasSeconds: false,
    ),
    _V2DateFormat(
      'yyyy/MM/dd HH:mm:ss',
      RegExp(
        r'^(?<y>\d{4})/(?<M>\d{2})/(?<d>\d{2}) (?<H>\d{2}):(?<m>\d{2}):(?<s>\d{2})$',
      ),
      hasTime: true,
      hasSeconds: true,
    ),
    _V2DateFormat(
      'yyyy/MM/dd HH:mm',
      RegExp(r'^(?<y>\d{4})/(?<M>\d{2})/(?<d>\d{2}) (?<H>\d{2}):(?<m>\d{2})$'),
      hasTime: true,
      hasSeconds: false,
    ),
    _V2DateFormat(
      'yyyy-MM-dd',
      RegExp(r'^(?<y>\d{4})-(?<M>\d{2})-(?<d>\d{2})$'),
      hasTime: false,
      hasSeconds: false,
    ),
    _V2DateFormat(
      'yyyy/MM/dd',
      RegExp(r'^(?<y>\d{4})/(?<M>\d{2})/(?<d>\d{2})$'),
      hasTime: false,
      hasSeconds: false,
    ),
  ];

  static DateTime? _parse(String value, _V2DateFormat format) {
    final RegExpMatch? match = format.pattern.firstMatch(value);
    if (match == null) {
      return null;
    }
    final int year = int.parse(match.namedGroup('y')!);
    final int month = int.parse(match.namedGroup('M')!);
    final int day = int.parse(match.namedGroup('d')!);
    final int hour = format.hasTime ? int.parse(match.namedGroup('H')!) : 0;
    final int minute = format.hasTime ? int.parse(match.namedGroup('m')!) : 0;
    final int second = format.hasSeconds
        ? int.parse(match.namedGroup('s')!)
        : 0;
    if (month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31 ||
        hour > 23 ||
        minute > 59 ||
        second > 59) {
      return null;
    }
    // DateTime 会把 2024-02-30 归一化成 3 月 1 日，这里显式拒绝非法日历日。
    final DateTime date = DateTime(year, month, day, hour, minute, second);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  static String _pad2(int value) => value.toString().padLeft(2, '0');
}

/// 一条 `dateFormat` 与其严格正则（命名组对应年/月/日/时/分/秒）。
class _V2DateFormat {
  const _V2DateFormat(
    this.name,
    this.pattern, {
    required this.hasTime,
    required this.hasSeconds,
  });

  final String name;
  final RegExp pattern;
  final bool hasTime;
  final bool hasSeconds;
}

/// 五列各自的下标，对应 Swift `parts(from:)` 返回的 tuple。
class _V2DateTimeParts {
  const _V2DateTimeParts(
    this.yearIndex,
    this.monthIndex,
    this.dayIndex,
    this.hour,
    this.minute,
  );

  final int yearIndex;
  final int monthIndex;
  final int dayIndex;
  final int hour;
  final int minute;

  int forColumn(int column) {
    switch (column) {
      case 0:
        return yearIndex;
      case 1:
        return monthIndex;
      case 2:
        return dayIndex;
      case 3:
        return hour;
      default:
        return minute;
    }
  }
}

int _clampInt(int value, int min, int max) =>
    value < min ? min : (value > max ? max : value);

/// 当月天数：2 月随闰年变 28/29，小月 30（对应 Calendar.range(of:.day,in:.month)）。
int _daysInMonth(int year, int month) {
  if (month == 2) {
    final bool leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    return leap ? 29 : 28;
  }
  const List<int> lengths = <int>[
    31,
    28,
    31,
    30,
    31,
    30,
    31,
    31,
    30,
    31,
    30,
    31,
  ];
  return lengths[month - 1];
}

/// 把文本拆成五列下标；解析不出来就落在「现在」，对应 Swift `parts(from:)`。
_V2DateTimeParts _partsFrom(String text) {
  final DateTime now = DateTime.now();
  final int current = now.year;
  final DateTime parsed = V2DateTimeText.dateFrom(text) ?? now;
  // 年份超出可选范围就夹到最近的一端（不静默换成今年）。
  final int offset = parsed.year - (current - 4);
  return _V2DateTimeParts(
    _clampInt(offset, 0, 4),
    _clampInt(parsed.month - 1, 0, 11),
    _clampInt(parsed.day - 1, 0, 30),
    _clampInt(parsed.hour, 0, 23),
    _clampInt(parsed.minute, 0, 59),
  );
}

/// 首帧 / 二次同步时把日下标收敛到「年列被夹到最近一端」后的当月天数，
/// 否则 FixedExtentScrollController(initialItem:) 会落在日列长度之外。
_V2DateTimeParts _clampParts(_V2DateTimeParts parts, int currentYear) {
  final int year = currentYear - 4 + parts.yearIndex;
  final int maxDayIndex = _daysInMonth(year, parts.monthIndex + 1) - 1;
  return _V2DateTimeParts(
    parts.yearIndex,
    parts.monthIndex,
    _clampInt(parts.dayIndex, 0, maxDayIndex),
    parts.hour,
    parts.minute,
  );
}

/// 自绘五列滚轮面板；「完成」回写 `yyyy-MM-dd HH:mm` 文本并关闭。
class V2DateTimePickerSheet extends StatefulWidget {
  const V2DateTimePickerSheet({
    super.key,
    required this.title,
    required this.onDone,
    required this.onCancel,
    this.initialText = '',
  });

  final String title;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;
  final String initialText;

  @override
  State<V2DateTimePickerSheet> createState() => _V2DateTimePickerSheetState();
}

class _V2DateTimePickerSheetState extends State<V2DateTimePickerSheet> {
  static const int _pastYears = 4;
  static const double _rowHeight = 44;
  static const double _wheelHeight = 220; // 5 行
  static const List<String> _columnTitles = <String>['年', '月', '日', '时', '分'];
  // .font(.custom(semiBold, size: 19)) / .custom(regular, size: 16)
  static const V2TextSpec _selectedSpec = V2TextSpec(
    19,
    FontWeight.w600,
    22,
    0,
  );
  static const V2TextSpec _normalSpec = V2TextSpec(16, FontWeight.w400, 20, 0);

  /// Read the clock on every use so a sheet left open across midnight
  /// (or New Year's Eve) doesn't stay pinned to the year it was opened.
  int get _currentYear => DateTime.now().year;
  late final List<FixedExtentScrollController> _controllers;
  late int _yearIndex;
  late int _monthIndex;
  late int _dayIndex;
  late int _hour;
  late int _minute;

  /// Column whose wheel is currently running a tap-initiated scroll animation.
  /// Intermediate `onSelectedItemChanged` callbacks must not clamp the day
  /// (3/31 → tap 12月 would otherwise pass a 30-day month and lose the 31st).
  int? _tapAnimatingColumn;
  int _tapAnimationGeneration = 0;

  @override
  void initState() {
    super.initState();
    final _V2DateTimeParts parts = _clampParts(
      _partsFrom(widget.initialText),
      _currentYear,
    );
    _yearIndex = parts.yearIndex;
    _monthIndex = parts.monthIndex;
    _dayIndex = parts.dayIndex;
    _hour = parts.hour;
    _minute = parts.minute;
    // 首帧就摆到正确位置（Swift init 里 State(initialValue:) 的作用）。
    _controllers = List<FixedExtentScrollController>.generate(
      _columnTitles.length,
      (int column) =>
          FixedExtentScrollController(initialItem: parts.forColumn(column)),
      growable: false,
    );
  }

  @override
  void didUpdateWidget(covariant V2DateTimePickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 对应 .onAppear(perform: syncFromText)：换一行 / 二次打开时纠正旧选择。
    if (oldWidget.initialText != widget.initialText) {
      _syncFromText();
    }
  }

  @override
  void dispose() {
    for (final FixedExtentScrollController controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncFromText() {
    final _V2DateTimeParts parts = _clampParts(
      _partsFrom(widget.initialText),
      _currentYear,
    );
    setState(() {
      _yearIndex = parts.yearIndex;
      _monthIndex = parts.monthIndex;
      _dayIndex = parts.dayIndex;
      _hour = parts.hour;
      _minute = parts.minute;
    });
    for (int column = 0; column < _controllers.length; column++) {
      final FixedExtentScrollController controller = _controllers[column];
      if (controller.hasClients) {
        controller.jumpToItem(parts.forColumn(column));
      }
    }
  }

  int get _selectedYear => _currentYear - _pastYears + _yearIndex;

  /// 日下标收敛：从 1 月 31 日切到 2 月时，31 号自动落到 28/29。
  int get _effectiveDayIndex =>
      _clampInt(_dayIndex, 0, _daysInMonth(_selectedYear, _monthIndex + 1) - 1);

  DateTime get _composed => DateTime(
    _selectedYear,
    _monthIndex + 1,
    _effectiveDayIndex + 1,
    _hour,
    _minute,
  );

  void _onColumnChanged(int column, int index) {
    if (!mounted) {
      return;
    }
    // While a tap animation rolls through intermediate rows, ignore every
    // wheel callback: the target column (and its day) was already applied in
    // _selectByTap, and only the completion of that animation may clamp the
    // day. Letting an intermediate month (e.g. April on the way to December)
    // clamp would silently turn 3/31 into 12/30.
    if (_tapAnimatingColumn != null) {
      return;
    }
    setState(() {
      if (column == 0) {
        _yearIndex = index;
      } else if (column == 1) {
        _monthIndex = index;
      } else if (column == 2) {
        _dayIndex = index;
      } else if (column == 3) {
        _hour = index;
      } else {
        _minute = index;
      }
    });
    _clampDay();
  }

  /// 月份 / 年份切换时把日列收敛到当月最大天数并同步滚轮位置。
  void _clampDay() {
    final int clamped = _effectiveDayIndex;
    if (clamped == _dayIndex) {
      return;
    }
    setState(() => _dayIndex = clamped);
    final FixedExtentScrollController dayController = _controllers[2];
    if (dayController.hasClients) {
      dayController.jumpToItem(clamped);
    }
  }

  /// 点某一行也能选中（滚轮之外多一条路，也便于辅助功能）。
  void _selectByTap(BuildContext context, int column, int index) {
    final FixedExtentScrollController controller = _controllers[column];
    // A newer tap owns the state; any older tap animation's completion is
    // ignored via the generation check.
    final int generation = ++_tapAnimationGeneration;
    _tapAnimatingColumn = null;
    // Apply the final target and its day clamp immediately, before the wheel
    // starts moving, so the composed value is 12/31 as soon as 12月 is tapped.
    _onColumnChanged(column, index);
    if (controller.hasClients && controller.selectedItem != index) {
      _tapAnimatingColumn = column;
      _animateTapTo(context, column, index, generation);
    }
  }

  Future<void> _animateTapTo(
    BuildContext context,
    int column,
    int index,
    int generation,
  ) async {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    try {
      await _controllers[column].animateToItem(
        index,
        duration: motion.duration(V2MotionDuration.fade),
        curve: motion.curve(V2MotionCurve.easeOut),
      );
    } catch (_) {
      // A newer tap/scroll cancelled this activity; it owns the final state.
    } finally {
      if (mounted && generation == _tapAnimationGeneration) {
        if (_tapAnimatingColumn == column) _tapAnimatingColumn = null;
        _clampDay();
      }
    }
  }

  void _done(BuildContext context) {
    widget.onDone(V2DateTimeText.text(_composed));
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    }
  }

  void _cancel(BuildContext context) {
    widget.onCancel();
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Swift 的 .presentationDetents([.height(352)]) 由调用方 route / bottom sheet 决定，
    // 这里只画内容并自裁上圆角（.presentationBackground(.clear) 之后系统不再帮裁）。
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.title,
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Color(0x9EFFFFFF)), // 白 .62
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[_buildHeader(context), _buildWheels(context)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: SizedBox(
        height: 44,
        child: Row(
          children: <Widget>[
            _buildHeaderButton(
              '取消',
              V2Type.label12.style(color: V2Color.text3),
              () => _cancel(context),
            ),
            const Spacer(),
            Text(widget.title, style: V2Type.title14.style()),
            const Spacer(),
            _buildHeaderButton(
              '完成',
              V2Type.title14.style(color: V2Color.accent),
              () => _done(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderButton(String label, TextStyle style, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          child: Text(label, style: style),
        ),
      ),
    );
  }

  Widget _buildWheels(BuildContext context) {
    final int dayCount = _daysInMonth(_selectedYear, _monthIndex + 1);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              children: <Widget>[
                for (final String name in _columnTitles)
                  Expanded(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: V2Type.note11b.style(color: V2Color.text3),
                    ),
                  ),
              ],
            ),
          ),
          Stack(
            children: <Widget>[
              // 选中行衬底：auraViolet@.22 + accent@.20 1px 描边，r14，高 40。
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: IgnorePointer(
                      child: Container(
                        height: _rowHeight - 4,
                        decoration: BoxDecoration(
                          color: V2Color.auraViolet.withValues(alpha: 0.22),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(14),
                          ),
                          border: Border.all(
                            color: V2Color.accent.withValues(alpha: 0.20),
                            width: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: _wheelHeight,
                child: Row(
                  children: <Widget>[
                    _buildWheel(
                      context,
                      column: 0,
                      columnName: '年',
                      childCount: _pastYears + 1,
                      selected: _yearIndex,
                      label: (int index) =>
                          (_currentYear - _pastYears + index).toString(),
                    ),
                    _buildWheel(
                      context,
                      column: 1,
                      columnName: '月',
                      childCount: 12,
                      selected: _monthIndex,
                      label: (int index) => (index + 1).toString(),
                    ),
                    _buildWheel(
                      context,
                      column: 2,
                      columnName: '日',
                      childCount: dayCount,
                      selected: _effectiveDayIndex,
                      label: (int index) => (index + 1).toString(),
                    ),
                    _buildWheel(
                      context,
                      column: 3,
                      columnName: '时',
                      childCount: 24,
                      selected: _hour,
                      label: (int index) => index.toString().padLeft(2, '0'),
                    ),
                    _buildWheel(
                      context,
                      column: 4,
                      columnName: '分',
                      childCount: 60,
                      selected: _minute,
                      label: (int index) => index.toString().padLeft(2, '0'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWheel(
    BuildContext context, {
    required int column,
    required String columnName,
    required int childCount,
    required int selected,
    required String Function(int index) label,
  }) {
    return Expanded(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        // 上下两端淡出：clear@0 / black@.18 / black@.82 / clear@1。
        shaderCallback: (Rect bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x00000000),
            Color(0xFF000000),
            Color(0xFF000000),
            Color(0x00000000),
          ],
          stops: <double>[0, 0.18, 0.82, 1],
        ).createShader(bounds),
        child: SizedBox(
          height: _wheelHeight,
          child: ListWheelScrollView.useDelegate(
            controller: _controllers[column],
            physics: const FixedExtentScrollPhysics(),
            itemExtent: _rowHeight,
            onSelectedItemChanged: (int index) =>
                _onColumnChanged(column, index),
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: childCount,
              builder: (BuildContext itemContext, int index) {
                final bool isOn = index == selected;
                final String value = label(index);
                return Semantics(
                  selected: isOn,
                  label: '$columnName $value',
                  excludeSemantics: true,
                  onTap: () => _selectByTap(context, column, index),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _selectByTap(context, column, index),
                    child: Container(
                      height: _rowHeight,
                      alignment: Alignment.center,
                      child: Text(
                        value,
                        // .monospacedDigit() → tabularFigures
                        style: (isOn ? _selectedSpec : _normalSpec).style(
                          color: isOn ? V2Color.accent : V2Color.text3,
                          tabular: true,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
