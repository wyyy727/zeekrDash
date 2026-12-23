// Shared loading / empty / error views for all five screens.
// Strings mirror the HTML empty/error captions (`能耗数据没有读到` etc.).

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'glass_card.dart';
import 'skeleton.dart';
import 'v2_icon.dart';

enum V2ViewState { loading, empty, error, ready }

class V2StateView extends StatelessWidget {
  const V2StateView({
    super.key,
    required this.state,
    required this.ready,
    this.emptyTitle = '暂无数据',
    this.emptyDescription = '下拉刷新可以再试一次',
    this.errorMessage = '数据没有读到',
    this.onRetry,
  });

  final V2ViewState state;
  final Widget ready;
  final String emptyTitle;
  final String emptyDescription;
  final String errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return switch (state) {
      V2ViewState.ready => ready,
      V2ViewState.loading => const V2LoadingState(),
      V2ViewState.empty => V2EmptyState(
        title: emptyTitle,
        description: emptyDescription,
      ),
      V2ViewState.error => V2ErrorState(
        message: errorMessage,
        onRetry: onRetry,
      ),
    };
  }
}

class V2LoadingState extends StatelessWidget {
  const V2LoadingState({super.key, this.label = '正在加载…'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      container: true,
      // The skeleton bars carry their own "加载中" semantics; hide them so a
      // screen reader announces the loading state once, not 6 times.
      excludeSemantics: true,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          V2SkeletonCard(lines: 3),
          SizedBox(height: V2Metrics.dashGap),
          V2SkeletonCard(lines: 2),
        ],
      ),
    );
  }
}

class V2EmptyState extends StatelessWidget {
  const V2EmptyState({
    super.key,
    required this.title,
    this.description,
    this.iconAsset = 'assets/icons/ic-chart.svg',
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? description;
  final String iconAsset;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          V2Icon(iconAsset, size: 28, color: V2Color.text3),
          const SizedBox(height: 10),
          Text(title, style: V2Type.emptyTitle.style()),
          if (description != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              description!,
              textAlign: TextAlign.center,
              style: V2Type.emptyDesc.style(color: V2Color.text3),
            ),
          ],
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: 12),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: V2Type.button14.style(color: V2Color.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class V2ErrorState extends StatelessWidget {
  const V2ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const V2Icon(
            'assets/icons/ic-shield.svg',
            size: 28,
            color: V2Color.bad,
          ),
          const SizedBox(height: 10),
          Text(message, style: V2Type.emptyTitle.style(color: V2Color.bad)),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              child: Text(
                '重试',
                style: V2Type.button14.style(color: V2Color.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
