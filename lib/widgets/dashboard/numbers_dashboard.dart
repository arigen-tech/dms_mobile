import 'package:flutter/material.dart';
import '../../models/dashboard_model.dart';
import '../common/stat_card.dart';

class NumbersDashboard extends StatefulWidget {
  const NumbersDashboard({
    super.key,
    required this.metrics,
    required this.onMetricTap,
    required this.languageCode,
    required this.translate,
  });

  final List<DashboardMetric> metrics;
  final ValueChanged<DashboardMetric> onMetricTap;
  final String languageCode;
  final Future<String> Function(String text) translate;

  @override
  State<NumbersDashboard> createState() => _NumbersDashboardState();
}

class _NumbersDashboardState extends State<NumbersDashboard>
    with SingleTickerProviderStateMixin {
  // One controller drives every card; each card animates in its own slice of
  // the timeline (no per-card timers, so nothing is left pending in tests).
  static const _entranceDuration = Duration(milliseconds: 650);
  static const _staggerStep = 0.04; // fraction of the timeline per card
  static const _maxStaggeredCards = 12; // later cards share the last slot
  static const _sliceLength = 0.5;
  static const _slideDistance = 16.0;

  late final AnimationController _entrance;
  bool _entranceStarted = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(vsync: this, duration: _entranceDuration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Play once. Respect the OS "reduce motion" setting.
    if (_entranceStarted) return;
    _entranceStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  int _columnsFor(double width) => width >= 1000
      ? 4
      : width >= 560
      ? 3
      : 2;

  // Keep the cards proportional while allowing room for larger text.
  double _cardHeightFor(BuildContext context, double cardWidth) {
    final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
    final baseHeight = (cardWidth * .48).clamp(132.0, 156.0);
    return (baseHeight + (textScale - 1).clamp(0.0, 2.0) * 60).toDouble();
  }

  Interval _sliceFor(int index) {
    final start = _staggerStep * index.clamp(0, _maxStaggeredCards);
    return Interval(start, start + _sliceLength, curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = _columnsFor(constraints.maxWidth);
      const crossAxisSpacing = 12.0;
      final cardWidth =
          (constraints.maxWidth - crossAxisSpacing * (columns - 1)) / columns;
      final cardHeight = _cardHeightFor(context, cardWidth);
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: widget.metrics.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: crossAxisSpacing,
          mainAxisSpacing: 12,
          mainAxisExtent: cardHeight,
        ),
        itemBuilder: (context, index) {
          final metric = widget.metrics[index];
          final slice = _sliceFor(index);
          return AnimatedBuilder(
            animation: _entrance,
            // The card is passed as `child` so it is NOT rebuilt every frame.
            child: StatCard(
              metric: metric,
              onTap: () => widget.onMetricTap(metric),
              languageCode: widget.languageCode,
              translate: widget.translate,
            ),
            builder: (context, child) {
              final t = slice.transform(_entrance.value);
              return Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, _slideDistance * (1 - t)),
                  child: child,
                ),
              );
            },
          );
        },
      );
    },
  );
}
