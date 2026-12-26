// 附近充电站卡片 + 展开列表 —— 以 `ZeekrDash/Features/Charges/NearbyStationsView.swift` 为准。
//
// 卡片：最近自营（无自营则最近）/ 最便宜快充 / 空闲最多 三个推荐位（从已加载的前 10
// 站里挑，与 Swift `picks` 口径一致），每站 2 行：推荐标签 + 站名居中行，下方距离 /
// 枪数 / 价格 / 导航。点右上角「N 站 ›」打开完整列表：距离/价格排序、快充/极氪自营/
// 停车免费筛选、分页取详情（每页 10，停车免费扫描与 Swift 一样有 30 条上限）、点行展开
// 分时电价 / 地址 / 停车说明 / 导航。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/alert.dart';
import '../../widgets/bottom_sheet.dart';
import '../../widgets/count_up.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/segmented.dart';
import '../../widgets/toast.dart';

const int _kPageSize = 10;
const int _kPriceScanMax = 30;

class V2NearbyStationsCard extends StatelessWidget {
  const V2NearbyStationsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final List<Map<String, dynamic>> stations = store.nearbyStations;
    // 卡片只从已加载的第一页（前 10 站）挑推荐位：这些站在加载首屏时已经补过
    // 详情，名字与价格不会是半截状态；与 Swift `model.sortedStations` 一致。
    final List<Map<String, dynamic>> firstPage = stations
        .take(_kPageSize)
        .toList(growable: false);
    final List<_StationPick> picks = _stationPicks(firstPage);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: V2GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text('附近充电站', style: V2Type.title14.style())),
                if (stations.isNotEmpty)
                  Semantics(
                    button: true,
                    label: '查看附近充电站列表，共 ${stations.length} 站',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openStationsSheet(context, stations.length),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '${stations.length} 站 ›',
                          style: V2Type.label12.style(color: V2Color.accent),
                        ),
                      ),
                    ),
                  )
                else if (store.locationError != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: store.phoneLocating
                        ? null
                        : () => unawaited(store.relocateNearbyStations()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        store.phoneLocating ? '定位中…' : '重新定位',
                        style: V2Type.label12.style(color: V2Color.accent),
                      ),
                    ),
                  ),
              ],
            ),
            if (stations.isEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                store.needsLogin
                    ? '登录后才会读取车辆位置并展示附近站'
                    : store.locationError ?? '正在查找附近充电站…',
                style: V2Type.label12
                    .copyWith(lineHeight: 18)
                    .style(color: V2Color.text3),
              ),
            ] else ...<Widget>[
              const SizedBox(height: 6),
              for (final _StationPick pick in picks)
                _RichStationRow(label: pick.label, station: pick.station),
            ],
          ],
        ),
      ),
    );
  }

  /// 与 Swift `picks` 同口径：只在前 10 站里挑、按 stationId 去重。
  List<_StationPick> _stationPicks(List<Map<String, dynamic>> sorted) {
    if (sorted.isEmpty) return const <_StationPick>[];
    final List<_StationPick> picks = <_StationPick>[];
    final Set<String> used = <String>{};
    String keyOf(Map<String, dynamic> s) =>
        '${s['stationId'] ?? s['id'] ?? ''}';

    Map<String, dynamic>? nearestSelf;
    for (final Map<String, dynamic> s in sorted) {
      if (s['selfOperate'] == true) {
        nearestSelf = s;
        break;
      }
    }
    final Map<String, dynamic> first = nearestSelf ?? sorted.first;
    picks.add(
      _StationPick(label: nearestSelf != null ? '最近自营' : '最近', station: first),
    );
    used.add(keyOf(first));

    // 最便宜快充：有快充枪且抓到总价，价格升序、同价距离升序。
    Map<String, dynamic>? cheap;
    double? cheapPrice;
    for (final Map<String, dynamic> s in sorted) {
      if (used.contains(keyOf(s))) continue;
      if ((v2Int(s['dcCount']) ?? 0) <= 0) continue;
      final double? price = _stationPrice(s);
      if (price == null) continue;
      if (cheap == null ||
          price < cheapPrice! ||
          (price == cheapPrice && _distanceOf(s) < _distanceOf(cheap))) {
        cheap = s;
        cheapPrice = price;
      }
    }
    if (cheap != null) {
      picks.add(_StationPick(label: '最便宜快充', station: cheap));
      used.add(keyOf(cheap));
    }

    // 空闲最多：可用快充枪 + 可用慢充枪最大，同数距离升序。
    Map<String, dynamic>? idle;
    int idleFree = -1;
    for (final Map<String, dynamic> s in sorted) {
      if (used.contains(keyOf(s))) continue;
      final int guns = _freeGuns(s);
      if (guns <= 0) continue;
      if (idle == null ||
          guns > idleFree ||
          (guns == idleFree && _distanceOf(s) < _distanceOf(idle))) {
        idle = s;
        idleFree = guns;
      }
    }
    if (idle != null) {
      picks.add(_StationPick(label: '空闲最多', station: idle));
    }
    return picks;
  }
}

class _StationPick {
  const _StationPick({required this.label, required this.station});

  final String label;
  final Map<String, dynamic> station;
}

class _RichStationRow extends StatelessWidget {
  const _RichStationRow({required this.label, required this.station});

  final String label;
  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    final String? guns = _gunText(station);
    final List<InlineSpan> meta = <InlineSpan>[
      TextSpan(
        text: _distanceText(station),
        style: V2Type.label12.style(color: V2Color.text3),
      ),
      if (guns != null)
        TextSpan(
          text: ' · $guns',
          style: V2Type.label12.style(
            color: _hasFreeGun(station) ? V2Color.text3 : V2Color.muted,
          ),
        ),
    ];
    final bool showSelfTag = station['selfOperate'] == true && label != '最近自营';
    return Container(
      margin: const EdgeInsets.only(top: 3, bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _PickTag(text: label),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _displayName(station),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.recName13.style(color: V2Color.text1),
                ),
              ),
              if (showSelfTag) ...<Widget>[
                const SizedBox(width: 8),
                const _SelfTag(),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: Text.rich(
                  TextSpan(children: meta),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 10),
              _CardPrice(price: _stationPrice(station)),
              const SizedBox(width: 10),
              _NavChip(station: station),
            ],
          ),
        ],
      ),
    );
  }
}

class _PickTag extends StatelessWidget {
  const _PickTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: V2Color.chipFill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: V2Type.pickTag10.style(color: V2Color.accent)),
    );
  }
}

class _SelfTag extends StatelessWidget {
  const _SelfTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: V2Color.tintWarn,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text('自营', style: V2Type.stTag10.style(color: V2Color.warn)),
    );
  }
}

class _CardPrice extends StatelessWidget {
  const _CardPrice({required this.price});

  final double? price;

  @override
  Widget build(BuildContext context) {
    final double? p = price;
    if (p == null) {
      return Text('价格 --', style: V2Type.stUnit11.style(color: V2Color.text3));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        V2CountUpText(
          value: p,
          decimals: 2,
          prefix: '¥',
          style: V2Type.segLabelOn.style(color: V2Color.info, tabular: true),
        ),
        const SizedBox(width: 1),
        Text('/kWh', style: V2Type.stUnit11.style(color: V2Color.text3)),
      ],
    );
  }
}

class _NavChip extends StatelessWidget {
  const _NavChip({required this.station});

  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '导航到 ${_rawName(station)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _requestNavigation(context, station),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: V2Color.accent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text('导航', style: V2Type.navSm11.style(color: Colors.white)),
        ),
      ),
    );
  }
}

void _openStationsSheet(BuildContext context, int count) {
  showV2BottomSheet<void>(
    context: context,
    title: '附近充电站',
    subtitle: '$count 站',
    closeTitle: '收起',
    heightRatio: 0.82,
    child: const _NearbyStationsSheet(),
  );
}

class _NearbyStationsSheet extends StatefulWidget {
  const _NearbyStationsSheet();

  @override
  State<_NearbyStationsSheet> createState() => _NearbyStationsSheetState();
}

class _NearbyStationsSheetState extends State<_NearbyStationsSheet> {
  final ScrollController _scroll = ScrollController();
  int _sort = 0; // 0 距离 / 1 价格
  bool _onlyFast = false; // 快充
  bool _onlySelf = false; // 极氪自营
  bool _onlyParkFree = false; // 停车免费
  int _limit = _kPageSize;
  int _scanCount = 0;
  bool _loading = false;
  int _gen = 0;
  int _loadingGen = -1;
  String? _expandedId;
  bool _loadMoreScheduled = false;

  bool get _hasFilter => _onlyFast || _onlySelf || _onlyParkFree;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureLoaded());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final ScrollPosition pos = _scroll.position;
    if (pos.maxScrollExtent <= 0) return;
    if (pos.pixels >= pos.maxScrollExtent - 120) _loadMore();
  }

  /// 与 Swift 的 footer `.onAppear { store.loadMore() }` 对齐：列表还没铺满
  /// 时没有滚动事件可等，footer 一旦进入构建范围就主动加载下一页。
  void _onFooterBuilt() {
    if (_loading || _loadMoreScheduled) return;
    _loadMoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
      if (mounted) _loadMore();
    });
  }

  /// 基础筛选（快充 / 自营），保持按距离升序（AppStore 已按距离排好，这里再稳定排一次）。
  List<Map<String, dynamic>> _basic(List<Map<String, dynamic>> all) {
    final List<Map<String, dynamic>> rows = all.where((Map<String, dynamic> s) {
      if (_onlyFast && (v2Int(s['dcCount']) ?? 0) <= 0) return false;
      if (_onlySelf && s['selfOperate'] != true) return false;
      return true;
    }).toList();
    rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      return _distanceOf(a).compareTo(_distanceOf(b));
    });
    return rows;
  }

  bool _isReady(Map<String, dynamic> s) =>
      s['detailAttempted'] == true || s['price'] != null;

  /// 当前扫描范围内满足停车免费的站。
  List<Map<String, dynamic>> _parkFreeMatches(
    List<Map<String, dynamic>> basic,
  ) {
    return basic.take(_scanCount).where((Map<String, dynamic> s) {
      final Object? p = s['price'];
      return p is Map && p['parkFree'] == true;
    }).toList();
  }

  Future<void> _ensureLoaded() async {
    if (!mounted) return;
    final int gen = _gen;
    if (_loading && _loadingGen == gen) return;
    setState(() {
      _loading = true;
      _loadingGen = gen;
    });
    try {
      final AppStore store = AppScope.of(context);
      final List<Map<String, dynamic>> basic = _basic(store.nearbyStations);
      if (_onlyParkFree) {
        // 停车免费必须逐站补详情才知道；与 Swift 一样逐批扫描，有 30 条上限。
        int attempts = 0;
        while (mounted && gen == _gen && attempts < 40) {
          final int matches = _parkFreeMatches(basic).length;
          if (matches >= _limit) break;
          final int ceiling = basic.length < _kPriceScanMax
              ? basic.length
              : _kPriceScanMax;
          if (_scanCount >= ceiling) break;
          final int end = (_scanCount + _kPageSize) > ceiling
              ? ceiling
              : (_scanCount + _kPageSize);
          final List<Map<String, dynamic>> batch = basic.sublist(
            _scanCount,
            end,
          );
          final List<Map<String, dynamic>> needFetch = batch
              .where((Map<String, dynamic> s) => !_isReady(s))
              .toList(growable: false);
          if (needFetch.isNotEmpty) {
            await store.enrichNearbyStationsPage(needFetch);
            if (!mounted || gen != _gen) return;
            final bool allReady = batch.every(_isReady);
            if (!allReady) {
              // store 正被另一处（例如刷新）占用：稍等再试，不推进游标。
              await Future<void>.delayed(const Duration(milliseconds: 150));
              attempts++;
              continue;
            }
          }
          _scanCount = end;
          if (mounted && gen == _gen) setState(() {});
        }
      } else {
        final List<Map<String, dynamic>> loaded = basic
            .take(_limit)
            .toList(growable: false);
        final List<Map<String, dynamic>> pending = loaded
            .where((Map<String, dynamic> s) => !_isReady(s))
            .toList(growable: false);
        if (pending.isNotEmpty) {
          await store.enrichNearbyStationsPage(pending);
          if (!mounted || gen != _gen) return;
          if (mounted) setState(() {});
        }
      }
    } finally {
      if (mounted && gen == _gen) {
        setState(() => _loading = false);
      }
    }
  }

  void _loadMore() {
    if (_loading || !mounted) return;
    final AppStore store = AppScope.of(context);
    final List<Map<String, dynamic>> basic = _basic(store.nearbyStations);
    if (_onlyParkFree) {
      final int ceiling = basic.length < _kPriceScanMax
          ? basic.length
          : _kPriceScanMax;
      if (_scanCount >= ceiling) return;
      setState(() {
        _limit += _kPageSize;
        _gen++;
        _loading = false;
      });
      unawaited(_ensureLoaded());
      return;
    }
    if (_limit >= basic.length) return;
    setState(() {
      _limit += _kPageSize;
      _gen++;
      _loading = false;
    });
    unawaited(_ensureLoaded());
  }

  void _resetPaging() {
    _gen++;
    _limit = _kPageSize;
    _scanCount = 0;
    _loading = false;
    _expandedId = null;
  }

  void _onToggleFilter(int which) {
    setState(() {
      if (which == 0) _onlyFast = !_onlyFast;
      if (which == 1) _onlySelf = !_onlySelf;
      if (which == 2) _onlyParkFree = !_onlyParkFree;
      _resetPaging();
    });
    unawaited(_ensureLoaded());
  }

  void _clearFilters() {
    setState(() {
      _onlyFast = false;
      _onlySelf = false;
      _onlyParkFree = false;
      _resetPaging();
    });
    unawaited(_ensureLoaded());
  }

  void _toggleExpanded(String id) {
    setState(() => _expandedId = _expandedId == id ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final List<Map<String, dynamic>> basic = _basic(store.nearbyStations);
    final List<Map<String, dynamic>> rows;
    if (_onlyParkFree) {
      rows = _parkFreeMatches(basic);
    } else {
      rows = basic.take(_limit).toList();
    }
    if (_sort == 1) {
      rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
        final double? pa = _stationPrice(a);
        final double? pb = _stationPrice(b);
        if (pa != null && pb != null) {
          final int byPrice = pa.compareTo(pb);
          if (byPrice != 0) return byPrice;
        } else if (pa != null) {
          return -1;
        } else if (pb != null) {
          return 1;
        }
        return _distanceOf(a).compareTo(_distanceOf(b));
      });
    } else {
      rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
        return _distanceOf(a).compareTo(_distanceOf(b));
      });
    }
    final bool priceAvailable = _hasAnyPrice(store.nearbyStations);
    final bool scannedAll = _onlyParkFree
        ? _scanCount >=
              (basic.length < _kPriceScanMax ? basic.length : _kPriceScanMax)
        : _limit >= basic.length;
    final bool hasMore = !scannedAll;
    final bool showFooter = _loading || hasMore || rows.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  priceAvailable ? '点卡片看分时电价' : '价格服务暂时不可用，以下仅显示距离与枪数。',
                  style: V2Type.label11.style(color: V2Color.text3),
                ),
              ),
              const SizedBox(width: 8),
              V2Segmented(
                labels: const <String>['距离', '价格'],
                selectedIndex: _sort,
                onChanged: (int i) => setState(() => _sort = i),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                _FilterChip(
                  text: '快充',
                  selected: _onlyFast,
                  onTap: () => _onToggleFilter(0),
                ),
                const SizedBox(width: 6),
                _FilterChip(
                  text: '极氪自营',
                  selected: _onlySelf,
                  onTap: () => _onToggleFilter(1),
                ),
                const SizedBox(width: 6),
                _FilterChip(
                  text: '停车免费',
                  selected: _onlyParkFree,
                  onTap: () => _onToggleFilter(2),
                ),
                if (_hasFilter) ...<Widget>[
                  const SizedBox(width: 6),
                  _FilterChip(
                    text: '清除',
                    selected: false,
                    onTap: _clearFilters,
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? _SheetEmpty(
                  hasFilter: _hasFilter,
                  loading: _loading,
                  onClear: _clearFilters,
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  itemCount: rows.length + 1,
                  itemBuilder: (BuildContext context, int index) {
                    if (index == rows.length) {
                      if (!showFooter) return const SizedBox.shrink();
                      if (hasMore) _onFooterBuilt();
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: Text(
                            _loading
                                ? '正在加载更多…'
                                : hasMore
                                ? '上滑加载更多'
                                : '已全部显示',
                            style: V2Type.label11.style(color: V2Color.text3),
                          ),
                        ),
                      );
                    }
                    final Map<String, dynamic> s = rows[index];
                    final String id = _stationKey(s, index);
                    final bool expanded = _expandedId == id;
                    return _SheetStationRow(
                      station: s,
                      expanded: expanded,
                      last: index == rows.length - 1,
                      onTap: () => _toggleExpanded(id),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Text(
            '位置仅用于本次查询，不落盘、不发给第三方。',
            style: V2Type.label11.style(color: V2Color.text3),
          ),
        ),
      ],
    );
  }
}

bool _hasAnyPrice(List<Map<String, dynamic>> stations) {
  return stations.any((Map<String, dynamic> s) => _stationPrice(s) != null);
}

class _SheetEmpty extends StatelessWidget {
  const _SheetEmpty({
    required this.hasFilter,
    required this.loading,
    required this.onClear,
  });

  final bool hasFilter;
  final bool loading;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Center(
        child: Text('正在加载…', style: V2Type.label12.style(color: V2Color.text3)),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              hasFilter ? '没有符合条件的充电站' : '附近没有查到充电站',
              style: V2Type.title14.style(),
            ),
            const SizedBox(height: 6),
            Text(
              hasFilter ? '可以放宽筛选条件，或清除后重新查看' : '可以稍后重试',
              style: V2Type.label12.style(color: V2Color.text3),
            ),
            if (hasFilter) ...<Widget>[
              const SizedBox(height: 12),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClear,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: V2Color.accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '清除筛选',
                    style: V2Type.label12.style(color: Colors.white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? V2Color.accent.withValues(alpha: 0.12)
                    : Colors.white,
                border: Border.all(
                  color: selected
                      ? V2Color.accent.withValues(alpha: 0.24)
                      : V2Color.hairline,
                  width: 1,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                text,
                style: (selected ? V2Type.segLabelOn : V2Type.segLabel).style(
                  color: selected ? V2Color.accent : V2Color.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetStationRow extends StatelessWidget {
  const _SheetStationRow({
    required this.station,
    required this.expanded,
    required this.last,
    required this.onTap,
  });

  final Map<String, dynamic> station;
  final bool expanded;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double? price = _stationPrice(station);
    return Container(
      decoration: last
          ? null
          : const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: V2Color.hairline, width: 1),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 42),
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _displayName(station),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: V2Type.stName13.style(color: V2Color.text1),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SheetHeadPrice(price: price),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _SheetMetaLine(station: station),
                ],
              ),
            ),
          ),
          if (expanded) _SheetDetail(station: station),
        ],
      ),
    );
  }
}

class _SheetHeadPrice extends StatelessWidget {
  const _SheetHeadPrice({required this.price});

  final double? price;

  @override
  Widget build(BuildContext context) {
    final double? p = price;
    if (p == null) {
      return Text('价格 --', style: V2Type.stUnit11.style(color: V2Color.muted));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        V2CountUpText(
          value: p,
          decimals: 2,
          prefix: '¥',
          style: V2Type.stName13.style(color: V2Color.info, tabular: true),
        ),
        const SizedBox(width: 1),
        Text('/度', style: V2Type.stUnit11.style(color: V2Color.info)),
      ],
    );
  }
}

class _SheetMetaLine extends StatelessWidget {
  const _SheetMetaLine({required this.station});

  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    final List<InlineSpan> spans = <InlineSpan>[
      TextSpan(
        text: _distanceText(station),
        style: V2Type.stMeta11.style(color: V2Color.text3),
      ),
    ];
    final String? guns = _gunText(station);
    if (guns != null) {
      spans.add(
        TextSpan(
          text: ' · $guns',
          style: V2Type.stMeta11.style(
            color: _hasFreeGun(station) ? V2Color.text3 : V2Color.muted,
          ),
        ),
      );
    }
    final double? score = v2Num(station['score']);
    if (score != null && score > 0 && score != 3.8) {
      final String text = score
          .toStringAsFixed(1)
          .replaceFirst(RegExp(r'\.0$'), '');
      spans.add(
        TextSpan(
          text: ' · 评分 $text',
          style: V2Type.stMeta11.style(color: V2Color.text3),
        ),
      );
    }
    return Row(
      children: <Widget>[
        Expanded(
          child: Text.rich(
            TextSpan(children: spans),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (station['selfOperate'] == true)
          Container(
            margin: const EdgeInsets.only(left: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: V2Color.tintWarn,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('自营', style: V2Type.stTag10.style(color: V2Color.warn)),
          ),
      ],
    );
  }
}

class _SheetDetail extends StatelessWidget {
  const _SheetDetail({required this.station});

  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = <Widget>[
      Padding(
        padding: const EdgeInsets.only(left: 8),
        child: _SheetPeriods(station: station),
      ),
    ];
    final String? guns = _gunText(station);
    final String address = '${station['address'] ?? ''}'.trim();
    if (guns != null || address.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(left: 8, top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (guns != null)
                Text(guns, style: V2Type.stInfo11.style(color: V2Color.text3)),
              if (guns != null) const SizedBox(height: 2),
              if (address.isNotEmpty)
                Text(
                  address,
                  style: V2Type.stInfo11.style(color: V2Color.text3),
                ),
            ],
          ),
        ),
      );
    }
    final List<String> notes = _noteLines(station);
    if (notes.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(left: 8, top: 6),
          child: Text(
            notes.join('\n'),
            style: V2Type.stNote11.style(color: V2Color.muted),
          ),
        ),
      );
    }
    children.add(
      Padding(
        padding: const EdgeInsets.only(left: 8, top: 6),
        child: _NavButton(station: station),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _SheetPeriods extends StatelessWidget {
  const _SheetPeriods({required this.station});

  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    final Object? raw = station['price'];
    if (raw is! Map) {
      return _plainRow('该站点暂时取不到价格', '--');
    }
    final Object? rawPeriods = raw['periods'];
    final List<Map> periods = rawPeriods is List
        ? rawPeriods.whereType<Map>().toList(growable: false)
        : const <Map>[];
    if (periods.isEmpty) {
      return _plainRow('分时电价未提供', '--');
    }
    final Object? current = raw['currentPeriod'];
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < periods.length; i++) {
      final Map p = periods[i];
      final String timeFrame = '${p['timeFrame'] ?? '--'}';
      final bool now = _isCurrentPeriod(current, i, timeFrame);
      final double? total = v2Num(p['total']);
      final Widget row = SizedBox(
        height: now ? 24 : 22,
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '$timeFrame${now ? ' · 当前' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (now ? V2Type.stPeriodNow11 : V2Type.stPeriod11).style(
                  color: now ? V2Color.info : V2Color.text3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              total == null ? '--' : '${total.toStringAsFixed(2)} 元/度',
              style: (now ? V2Type.stPeriodNow11 : V2Type.stPeriod11).style(
                color: now ? V2Color.info : V2Color.text1,
              ),
            ),
          ],
        ),
      );
      rows.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: now
              ? Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: V2Color.tintInfo,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: row,
                )
              : row,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  Widget _plainRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: V2Type.stPeriod11.style(color: V2Color.text3),
            ),
          ),
          const SizedBox(width: 8),
          Text(value, style: V2Type.stPeriod11.style(color: V2Color.text1)),
        ],
      ),
    );
  }
}

bool _isCurrentPeriod(Object? current, int index, String timeFrame) {
  if (current == null) return false;
  if (current is num) return current.toInt() == index;
  final String text = '$current'.trim();
  if (text.isEmpty) return false;
  return text == timeFrame || text == '$index';
}

List<String> _noteLines(Map<String, dynamic> station) {
  final Object? raw = station['price'];
  if (raw is! Map) return const <String>[];
  final List<String> lines = <String>[];
  final String desc = '${raw['feeDesc'] ?? ''}'.trim();
  if (desc.isNotEmpty) lines.add(desc);
  final String parking = '${raw['parkingFee'] ?? ''}'.trim();
  if (parking.isNotEmpty) {
    lines.add('停车：$parking${raw['parkFree'] == true ? '（免费）' : ''}');
  }
  if (raw['holdFee'] == true) lines.add('超时占用另收占位费');
  return lines;
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.station});

  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '导航到这里',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _requestNavigation(context, station),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: V2Color.accent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '导航到这里',
            style: V2Type.stBtn13.style(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// 弹出导航确认，用户确认后交给系统地图；坐标缺失/越界先提示且不发任何请求。
Future<void> _requestNavigation(
  BuildContext context,
  Map<String, dynamic> station,
) async {
  final double? lat = v2Num(station['lat'] ?? station['latitude']);
  final double? lng = v2Num(station['lng'] ?? station['longitude']);
  if (lat == null || lng == null) {
    V2Toast.show(context, '该站点缺少坐标，无法导航');
    return;
  }
  if (lat < -90 ||
      lat > 90 ||
      lng < -180 ||
      lng > 180 ||
      (lat == 0 && lng == 0)) {
    V2Toast.show(context, '该站点坐标异常，无法导航');
    return;
  }
  final String rawName = _rawName(station);
  final Uri uri = Uri.https('uri.amap.com', '/navigation', <String, String>{
    'to': '$lng,$lat,$rawName',
    'mode': 'car',
    'policy': '0',
    'coordinate': 'gaode',
    'callnative': '1',
    'src': 'zeekrdash',
  });
  await showV2Alert<bool>(
    context: context,
    item: true,
    title: '用地图导航？',
    message:
        '将打开地图 App 规划到「${rawName.isEmpty ? '充电站' : rawName}」的驾车路线，会离开 ZeekrDash。',
    confirmTitle: '打开地图',
    cancelTitle: '取消',
    onConfirm: (_) {
      unawaited(_openMapUri(context, uri));
    },
  );
}

Future<void> _openMapUri(BuildContext context, Uri uri) async {
  bool opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    V2Toast.show(context, '没有可用的地图应用');
  }
}

String _displayName(Map<String, dynamic> s) {
  final String name = _rawName(s);
  return name.isEmpty ? '充电站' : name;
}

String _rawName(Map<String, dynamic> s) {
  return '${s['name'] ?? s['stationName'] ?? s['title'] ?? ''}'.trim();
}

double _distanceOf(Map<String, dynamic> s) {
  return v2Num(s['distanceKm']) ?? double.infinity;
}

String _distanceText(Map<String, dynamic> s) {
  final double? d = v2Num(s['distanceKm']);
  return d == null ? '--' : '${d.toStringAsFixed(2)} km';
}

double? _stationPrice(Map<String, dynamic> s) {
  final Object? raw = s['price'];
  if (raw is Map) return v2Num(raw['totalPrice'] ?? raw['total']);
  return v2Num(raw);
}

int _freeGuns(Map<String, dynamic> s) {
  return (v2Int(s['ableDcCount']) ?? 0) + (v2Int(s['ableAcCount']) ?? 0);
}

bool _hasFreeGun(Map<String, dynamic> s) {
  final int? total = v2Int(s['totalCount']);
  if (total == null || total <= 0) return true;
  return v2Int(s['availableCount']) != 0;
}

String? _gunText(Map<String, dynamic> s) {
  final int? dc = v2Int(s['dcCount']);
  final int? ac = v2Int(s['acCount']);
  final int? total = v2Int(s['totalCount']);
  final int? ableDc = v2Int(s['ableDcCount']);
  final int? ableAc = v2Int(s['ableAcCount']);
  final int? available = v2Int(s['availableCount']);
  final List<String> parts = <String>[];
  if (dc != null && dc > 0) parts.add('快充 ${ableDc ?? '--'}/$dc');
  if (ac != null && ac > 0) parts.add('慢充 ${ableAc ?? '--'}/$ac');
  if (parts.isEmpty && total != null && total > 0) {
    parts.add('可用 ${available ?? '--'}/$total');
  }
  return parts.isEmpty ? null : parts.join(' · ');
}

String _stationKey(Map<String, dynamic> s, int index) {
  final String id = '${s['stationId'] ?? s['id'] ?? ''}';
  return id.isNotEmpty ? id : '$index:${_rawName(s)}:${s['lat']}';
}

/// 新版附近充电站面板（Ardot 07 附近充电站 / 08 站点全部展开）：
/// 距离/价格排序 + 快充/自营/停车免费筛选 + 主站大卡 & 普通站点行卡；
/// 点任意站点打开 Ardot 09 风格详情弹层（分时电价 + 地址 + 停车 + 导航）。
/// 数据与字段仍走 `AppStore.nearbyStations` / `enrichNearbyStationsPage`，完全复用旧逻辑。
class NearbyStationsPanel extends StatefulWidget {
  const NearbyStationsPanel({super.key});

  @override
  State<NearbyStationsPanel> createState() => _NearbyStationsPanelState();
}

class _NearbyStationsPanelState extends State<NearbyStationsPanel> {
  bool _priceSort = false;
  bool _onlyFast = false;
  bool _onlySelf = false;
  bool _onlyParkFree = false;
  bool _showAll = false;
  int _limit = _kPageSize;
  bool _enrichScheduled = false;
  AppStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppStore store = AppScope.of(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_onStore);
      _store = store;
      store.addListener(_onStore);
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  bool _isReady(Map<String, dynamic> s) =>
      s['detailAttempted'] == true || s['price'] != null;

  void _scheduleEnrich(List<Map<String, dynamic>> visible) {
    if (_enrichScheduled) return;
    final List<Map<String, dynamic>> pending = visible
        .where((Map<String, dynamic> s) => !_isReady(s))
        .toList(growable: false);
    if (pending.isEmpty) return;
    _enrichScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _enrichScheduled = false;
      if (!mounted) return;
      final AppStore? store = _store;
      if (store == null) return;
      await store.enrichNearbyStationsPage(pending);
    });
  }

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> all) {
    final List<Map<String, dynamic>> rows = all.where((Map<String, dynamic> s) {
      if (_onlyFast && (v2Int(s['dcCount']) ?? 0) <= 0) return false;
      if (_onlySelf && s['selfOperate'] != true) return false;
      if (_onlyParkFree) {
        final Object? pr = s['price'];
        if (pr is! Map || pr['parkFree'] != true) return false;
      }
      return true;
    }).toList();
    rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      if (_priceSort) {
        final double? pa = _stationPrice(a);
        final double? pb = _stationPrice(b);
        if (pa != null && pb != null) {
          final int c = pa.compareTo(pb);
          if (c != 0) return c;
        } else if (pa != null) {
          return -1;
        } else if (pb != null) {
          return 1;
        }
      }
      return _distanceOf(a).compareTo(_distanceOf(b));
    });
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final List<Map<String, dynamic>> basic = _filtered(store.nearbyStations);
    final bool hasFilter = _onlyFast || _onlySelf || _onlyParkFree;
    final int countLabel = basic.length;
    final int takeCount = _showAll
        ? (_limit < basic.length ? _limit : basic.length)
        : (basic.length < 3 ? basic.length : 3);
    final List<Map<String, dynamic>> shown = basic
        .take(takeCount)
        .toList(growable: false);
    _scheduleEnrich(shown);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: <Widget>[
              _PanelChip(
                label: '距离优先',
                solid: !_priceSort,
                active: !_priceSort,
                onTap: () => setState(() => _priceSort = false),
              ),
              const SizedBox(width: 8),
              _PanelChip(
                label: '价格优先',
                solid: _priceSort,
                active: _priceSort,
                onTap: () => setState(() => _priceSort = true),
              ),
              const SizedBox(width: 8),
              _PanelChip(
                label: '快充',
                solid: false,
                active: _onlyFast,
                onTap: () => setState(() => _onlyFast = !_onlyFast),
              ),
              const SizedBox(width: 8),
              _PanelChip(
                label: '极氪自营',
                solid: false,
                active: _onlySelf,
                onTap: () => setState(() => _onlySelf = !_onlySelf),
              ),
              const SizedBox(width: 8),
              _PanelChip(
                label: '停车免费',
                solid: false,
                active: _onlyParkFree,
                onTap: () => setState(() => _onlyParkFree = !_onlyParkFree),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                hasFilter ? '筛选出 $countLabel 站' : '点卡片看分时电价',
                style: V2Type.label11
                    .copyWith(size: 10, weight: FontWeight.w400)
                    .style(color: V2Color.text3),
              ),
            ),
            if (basic.length > 3)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  _showAll = !_showAll;
                  if (!_showAll) _limit = _kPageSize;
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    _showAll ? '收起' : '全部 $countLabel 站 ›',
                    style: V2Type.label11.style(color: V2Color.accent),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (basic.isEmpty)
          V2GlassCard(
            child: Column(
              children: <Widget>[
                Text(
                  store.locationError ??
                      (store.nearbyStations.isEmpty
                          ? '正在查找附近充电站…'
                          : '没有符合筛选条件的站点'),
                  textAlign: TextAlign.center,
                  style: V2Type.label12
                      .copyWith(lineHeight: 18)
                      .style(color: V2Color.text3),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  children: <Widget>[
                    if (hasFilter)
                      _SmallActionBtn(
                        label: '清除筛选',
                        onTap: () => setState(() {
                          _onlyFast = false;
                          _onlySelf = false;
                          _onlyParkFree = false;
                        }),
                      ),
                    _SmallActionBtn(
                      label: store.phoneLocating
                          ? '定位中…'
                          : (store.locationError != null ? '重新定位' : '刷新'),
                      primary: true,
                      onTap: () => unawaited(
                        store.phoneLocating
                            ? Future<void>.value()
                            : store.locationError != null
                            ? store.relocateNearbyStations()
                            : store.refresh(reason: 'stations-retry'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else ...<Widget>[
          for (var i = 0; i < shown.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: i == 0
                  ? _MainStationCard(
                      station: shown[i],
                      onTap: () => showStationDetailSheet(context, shown[i]),
                    )
                  : _CompactStationCard(
                      station: shown[i],
                      onTap: () => showStationDetailSheet(context, shown[i]),
                    ),
            ),
          if (_showAll && takeCount < basic.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Center(
                child: _SmallActionBtn(
                  label: '加载更多（已显示 ${shown.length}/$countLabel）',
                  onTap: () => setState(() => _limit += _kPageSize),
                ),
              ),
            )
          else if (_showAll)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '已全部显示',
                textAlign: TextAlign.center,
                style: V2Type.label11
                    .copyWith(size: 10, weight: FontWeight.w400)
                    .style(color: V2Color.text3),
              ),
            ),
        ],
        Text(
          '位置仅用于本次查询，不落盘、不发给第三方。',
          style: V2Type.label11
              .copyWith(size: 10, weight: FontWeight.w400)
              .style(color: V2Color.text3),
        ),
      ],
    );
  }
}

class _PanelChip extends StatelessWidget {
  const _PanelChip({
    required this.label,
    required this.solid,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool solid;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color bg = solid
        ? V2Color.accent
        : active
        ? V2Color.tintAccent
        : Colors.white;
    final Color fg = solid
        ? Colors.white
        : active
        ? V2Color.accent
        : V2Color.text2;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: solid ? V2Color.accent : V2Color.cardStroke,
          ),
        ),
        child: Text(
          label,
          style: V2Type.label11
              .copyWith(
                size: 10.5,
                weight: solid || active ? FontWeight.w600 : FontWeight.w500,
              )
              .style(color: fg),
        ),
      ),
    );
  }
}

class _SmallActionBtn extends StatelessWidget {
  const _SmallActionBtn({
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary ? V2Color.accent : V2Color.tintAccent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: V2Type.label12.style(
              color: primary ? Colors.white : V2Color.accent,
            ),
          ),
        ),
      ),
    );
  }
}

String _priceTextOf(Map<String, dynamic> station) {
  final double? p = _stationPrice(station);
  return p == null ? '价格 --' : '¥${p.toStringAsFixed(2)}/度';
}

String? _parkingBrief(Map<String, dynamic> station) {
  final Object? raw = station['price'];
  if (raw is Map) {
    final String fee = '${raw['parkingFee'] ?? ''}'.trim();
    if (fee.isNotEmpty) {
      return '停车 $fee${raw['parkFree'] == true ? '（免费）' : ''}';
    }
    if (raw['parkFree'] == true) return '停车免费';
  }
  return null;
}

class _MainStationCard extends StatelessWidget {
  const _MainStationCard({required this.station, required this.onTap});

  final Map<String, dynamic> station;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool self = station['selfOperate'] == true;
    final String? guns = _gunText(station);
    final String meta = <String>[_distanceText(station), ?guns].join(' · ');
    final String? parking = _parkingBrief(station);
    return V2GlassCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        _displayName(station),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V2Type.title14
                            .copyWith(size: 15, weight: FontWeight.w700)
                            .style(color: V2Color.text1),
                      ),
                    ),
                    if (self) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: V2Color.tintAccent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '极氪自营',
                          style: V2Type.label11
                              .copyWith(size: 10, weight: FontWeight.w500)
                              .style(color: V2Color.accent),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _priceTextOf(station),
                style: V2Type.label12
                    .copyWith(weight: FontWeight.w700)
                    .style(color: V2Color.accent),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: V2Type.label11
                .copyWith(weight: FontWeight.w400)
                .style(color: V2Color.text3),
          ),
          const SizedBox(height: 8),
          Divider(height: 1, thickness: 1, color: V2Color.separator),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  parking ?? '停车费用以站点公示为准',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.label11
                      .copyWith(size: 10, weight: FontWeight.w400)
                      .style(color: V2Color.text3),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _requestNavigation(context, station),
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: V2Color.accent,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    '导航到这里',
                    style: V2Type.label11
                        .copyWith(size: 10, weight: FontWeight.w700)
                        .style(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactStationCard extends StatelessWidget {
  const _CompactStationCard({required this.station, required this.onTap});

  final Map<String, dynamic> station;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String? guns = _gunText(station);
    final String meta = <String>[_distanceText(station), ?guns].join(' · ');
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _displayName(station),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.body14m.style(color: V2Color.text1),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _priceTextOf(station),
                style: V2Type.label12
                    .copyWith(weight: FontWeight.w700)
                    .style(color: V2Color.accent),
              ),
              const SizedBox(width: 8),
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: V2Color.tintMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '›',
                  style: TextStyle(fontSize: 14, color: V2Color.text3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: V2Type.label11
                .copyWith(weight: FontWeight.w400)
                .style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }
}

/// Ardot 09「站点详情」弹层：当前电价高亮块 + 分时电价列表（当前时段主题色高亮）
/// + 站点地址 + 停车与占位 + 导航到这里 + 位置隐私说明。
Future<void> showStationDetailSheet(
  BuildContext context,
  Map<String, dynamic> station,
) {
  return showV2BottomSheet<void>(
    context: context,
    title: _displayName(station),
    closeTitle: '关闭',
    heightRatio: 0.86,
    hugContent: true,
    child: _StationDetailContent(station: station),
  );
}

class _StationDetailContent extends StatefulWidget {
  const _StationDetailContent({required this.station});

  final Map<String, dynamic> station;

  @override
  State<_StationDetailContent> createState() => _StationDetailContentState();
}

class _StationDetailContentState extends State<_StationDetailContent> {
  AppStore? _store;
  String get _key =>
      '${widget.station['stationId'] ?? widget.station['id'] ?? ''}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final AppStore store = AppScope.of(context);
      unawaited(
        store.enrichNearbyStationsPage(<Map<String, dynamic>>[widget.station]),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppStore store = AppScope.of(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_onStore);
      _store = store;
      store.addListener(_onStore);
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  Map<String, dynamic> get _current {
    if (_key.isNotEmpty) {
      for (final Map<String, dynamic> s
          in _store?.nearbyStations ?? const <Map<String, dynamic>>[]) {
        if ('${s['stationId'] ?? s['id'] ?? ''}' == _key) return s;
      }
    }
    return widget.station;
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> s = _current;
    final bool self = s['selfOperate'] == true;
    final String? guns = _gunText(s);
    final double? price = _stationPrice(s);
    final String meta = <String>[
      _distanceText(s),
      self ? '极氪自营' : '公共充电站',
      ?guns,
    ].join(' · ');
    final String address = '${s['address'] ?? ''}'.trim();
    final List<String> notes = _noteLines(s);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            meta,
            maxLines: 2,
            style: V2Type.label11
                .copyWith(weight: FontWeight.w400)
                .style(color: V2Color.text3),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: V2Color.tintAccent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '当前电价',
                      style: V2Type.label11
                          .copyWith(size: 10, weight: FontWeight.w500)
                          .style(color: V2Color.accent),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        Text(
                          price == null ? '--' : '¥${price.toStringAsFixed(2)}',
                          style: V2Type.title14
                              .copyWith(size: 22, weight: FontWeight.w700)
                              .style(color: V2Color.accent),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '/ 度',
                          style: V2Type.label11.style(color: V2Color.accent),
                        ),
                      ],
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  guns ?? '枪位信息 --',
                  style: V2Type.label11
                      .copyWith(size: 10, weight: FontWeight.w500)
                      .style(color: V2Color.text1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('分时电价', style: V2Type.title14.style(color: V2Color.text1)),
          const SizedBox(height: 6),
          _DetailPeriods(station: s),
          const SizedBox(height: 12),
          Divider(height: 1, thickness: 1, color: V2Color.separator),
          const SizedBox(height: 10),
          Text('站点地址', style: V2Type.label12.style(color: V2Color.text1)),
          const SizedBox(height: 3),
          Text(
            address.isEmpty ? '暂未获取站点地址' : address,
            style: V2Type.label11
                .copyWith(weight: FontWeight.w400)
                .style(color: V2Color.text3),
          ),
          const SizedBox(height: 8),
          Text('停车与占位', style: V2Type.label12.style(color: V2Color.text1)),
          const SizedBox(height: 3),
          Text(
            notes.isEmpty ? '停车与占位费用以站点公示为准' : notes.join('\n'),
            style: V2Type.label11
                .copyWith(weight: FontWeight.w400, lineHeight: 17)
                .style(color: V2Color.text3),
          ),
          const SizedBox(height: 14),
          Semantics(
            button: true,
            label: '导航到这里',
            child: Material(
              color: V2Color.accent,
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => _requestNavigation(context, s),
                child: const SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      '导航到这里',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '位置仅用于本次查询，不落盘、不发给第三方。',
            style: V2Type.label11
                .copyWith(size: 10, weight: FontWeight.w400)
                .style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }
}

class _DetailPeriods extends StatelessWidget {
  const _DetailPeriods({required this.station});

  final Map<String, dynamic> station;

  @override
  Widget build(BuildContext context) {
    final Object? raw = station['price'];
    final List<Map> periods = raw is Map && raw['periods'] is List
        ? (raw['periods'] as List).whereType<Map>().toList(growable: false)
        : const <Map>[];
    if (periods.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          '分时电价未提供',
          style: V2Type.label11.style(color: V2Color.text3),
        ),
      );
    }
    final Object? current = raw is Map ? raw['currentPeriod'] : null;
    return Column(
      children: <Widget>[
        for (int i = 0; i < periods.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _periodRow(periods[i], i, current),
          ),
      ],
    );
  }

  Widget _periodRow(Map p, int index, Object? current) {
    final String tf = '${p['timeFrame'] ?? '--'}';
    final bool now = _isCurrentPeriod(current, index, tf);
    final double? total = v2Num(p['total'] ?? p['totalPrice']);
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: now
            ? V2Color.tintAccent
            : V2Color.tintMuted.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              tf,
              style: V2Type.label11
                  .copyWith(weight: now ? FontWeight.w700 : FontWeight.w400)
                  .style(color: now ? V2Color.accent : V2Color.text2),
            ),
          ),
          if (now) ...<Widget>[
            Text(
              '当前',
              style: V2Type.label11
                  .copyWith(size: 9, weight: FontWeight.w700)
                  .style(color: V2Color.accent),
            ),
            const SizedBox(width: 10),
          ],
          Text(
            total == null ? '--' : '¥${total.toStringAsFixed(2)}',
            style: V2Type.label11
                .copyWith(weight: now ? FontWeight.w700 : FontWeight.w500)
                .style(color: now ? V2Color.accent : V2Color.text1),
          ),
        ],
      ),
    );
  }
}
