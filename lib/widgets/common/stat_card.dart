import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/dashboard_model.dart';

class StatCard extends StatefulWidget {
  const StatCard({
    super.key,
    required this.metric,
    this.onTap,
    this.languageCode = 'en',
    this.translate,
    this.iconOverride,
    this.valueSuffix = '',
    this.progressValue,
  });
  final DashboardMetric metric;
  final VoidCallback? onTap;
  final String languageCode;
  final Future<String> Function(String text)? translate;
  final IconData? iconOverride;
  final String valueSuffix;
  final double? progressValue;

  @override
  State<StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<StatCard> {
  // Cached so the translation is requested once per label/language instead of
  // on every rebuild (the old FutureBuilder re-fired the request each build).
  Future<String>? _translatedLabel;

  @override
  void initState() {
    super.initState();
    _translatedLabel = _requestTranslation();
  }

  @override
  void didUpdateWidget(StatCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metric.label != widget.metric.label ||
        oldWidget.languageCode != widget.languageCode ||
        (oldWidget.translate == null) != (widget.translate == null)) {
      _translatedLabel = _requestTranslation();
    }
  }

  Future<String>? _requestTranslation() {
    final translator = widget.translate;
    if (translator == null || widget.languageCode.toLowerCase() == 'en') {
      return null;
    }
    return translator(widget.metric.label);
  }

  IconData get _icon =>
      widget.iconOverride ??
      switch (widget.metric.label) {
        'Total Users' ||
        'Branch Users' ||
        'Department Users' ||
        'Total Pending Users' => Icons.people_alt_outlined,
        'Pending Users' ||
        'Pending' ||
        'Pending Documents' => Icons.pending_actions,
        'Departments' ||
        'Total Departments' ||
        'Total Branches' => Icons.corporate_fare_outlined,
        'Approved' || 'Approved Documents' => Icons.check_circle_outline,
        'Rejected' || 'Rejected Documents' => Icons.cancel_outlined,
        'Trash' || 'Trash Documents' => Icons.delete_outline,
        _ => Icons.folder_copy_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final color = Color(widget.metric.color);
    final compact = MediaQuery.sizeOf(context).width < 560;
    final iconSize = compact ? 50.0 : 64.0;
    return MergeSemantics(
      child: Card(
        color: Colors.white,
        elevation: 0.5,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(18),
          splashColor: color.withValues(alpha: .08),
          highlightColor: color.withValues(alpha: .04),
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: iconSize,
                        height: iconSize,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .09),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _icon,
                          size: compact ? 26 : 32,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.onTap != null)
                              Icon(
                                Icons.arrow_outward_rounded,
                                size: 20,
                                color: color,
                              ),
                            if (widget.onTap != null) const SizedBox(height: 4),
                            _metricValue(context, compact: compact),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _metricLabel(),
                if (widget.progressValue != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: widget.progressValue!.clamp(0, 1),
                      minHeight: 6,
                      backgroundColor: AppColors.border,
                      color: color,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Whole numbers count up from 0 on first build (and between old/new values
  /// on refresh) and get thousands separators. Anything else renders as-is.
  Widget _metricValue(BuildContext context, {required bool compact}) {
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(
      color: Colors.black,
      fontSize: compact ? 28 : 32,
      fontWeight: FontWeight.w800,
      height: 1,
      // Equal-width digits so the number doesn't jitter while counting.
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: widget.metric.value.toDouble()),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) => Text(
        '${_formatCount(animated.round())}${widget.valueSuffix}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }

  static String _formatCount(int value) {
    final digits = value.abs().toString();
    final out = StringBuffer(value < 0 ? '-' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  Widget _metricLabel() {
    const style = TextStyle(
      color: AppColors.textSecondary,
      height: 1.1,
      fontSize: 14,
      fontWeight: FontWeight.w500,
    );
    final pending = _translatedLabel;
    if (pending == null) {
      return Text(
        widget.metric.label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    return FutureBuilder<String>(
      future: pending,
      builder: (context, snapshot) {
        final text = Text(
          snapshot.data ?? widget.metric.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
        return snapshot.hasError
            ? Tooltip(
                message: 'Translation unavailable: ${snapshot.error}',
                child: text,
              )
            : text;
      },
    );
  }
}
