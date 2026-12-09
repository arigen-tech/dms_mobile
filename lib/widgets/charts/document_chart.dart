import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/dashboard_model.dart';

class DocumentChart extends StatelessWidget {
  const DocumentChart({
    super.key,
    required this.data,
    this.type,
    this.height = 190,
  });

  final GraphData data;
  final GraphChartType? type;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _DocumentChartPainter(
        data: data,
        type: type ?? data.chartType,
        textDirection: Directionality.of(context),
      ),
    ),
  );
}

class DocumentChartLegend extends StatelessWidget {
  const DocumentChartLegend({super.key, required this.data});

  final GraphData data;

  List<GraphSeries> get _items {
    if (data.series.isNotEmpty) return data.series;
    const colors = [0xFFEF3030, 0xFF81C995, 0xFFF5AE4E, 0xFF4285F4];
    return [
      for (var index = 0; index < data.labels.length; index++)
        if (index < data.values.length)
          GraphSeries(
            name: data.labels[index],
            values: [data.values[index]],
            color: colors[index % colors.length],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 260 && _items.length <= 4) {
        return Row(
          children: [
            for (final item in _items)
              Expanded(
                child: Center(
                  child: _legendItem(item, context: context, compact: true),
                ),
              ),
          ],
        );
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in _items)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _legendItem(item, context: context),
              ),
          ],
        ),
      );
    },
  );

  Widget _legendItem(
    GraphSeries item, {
    required BuildContext context,
    bool compact = false,
  }) {
    final label = Text(
      item.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: Color(item.color),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        if (compact) Flexible(child: label) else label,
      ],
    );
  }
}

class _DocumentChartPainter extends CustomPainter {
  _DocumentChartPainter({
    required this.data,
    required this.type,
    required this.textDirection,
  });

  final GraphData data;
  final GraphChartType type;
  final TextDirection textDirection;

  List<GraphSeries> get _series => data.series.isNotEmpty
      ? data.series
      : [
          GraphSeries(
            name: data.title,
            values: data.values,
            color: AppColors.accent.toARGB32(),
          ),
        ];

  @override
  void paint(Canvas canvas, Size size) {
    if (data.labels.isEmpty) return;
    switch (type) {
      case GraphChartType.bar:
        _paintBars(canvas, size);
      case GraphChartType.line:
        _paintLines(canvas, size);
      case GraphChartType.radar:
        _paintRadar(canvas, size);
      case GraphChartType.doughnut:
        _paintDoughnut(canvas, size);
    }
  }

  void _paintBars(Canvas canvas, Size size) {
    const left = 34.0;
    const right = 8.0;
    const top = 8.0;
    const bottom = 38.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      math.max(left + 1, size.width - right),
      math.max(top + 1, size.height - bottom),
    );
    final series = _series.where((item) => item.values.isNotEmpty).toList();
    if (series.isEmpty) return;
    final maxValue = series
        .expand((item) => item.values)
        .fold<double>(0, math.max);
    final scale = maxValue == 0 ? 1.0 : maxValue * 1.1;
    _paintAxes(canvas, plot, scale);
    final slot = plot.width / data.labels.length;
    final groupWidth = slot * .72;
    final barWidth = groupWidth / series.length;
    for (var labelIndex = 0; labelIndex < data.labels.length; labelIndex++) {
      for (var seriesIndex = 0; seriesIndex < series.length; seriesIndex++) {
        final values = series[seriesIndex].values;
        if (labelIndex >= values.length) continue;
        final barHeight = values[labelIndex] / scale * plot.height;
        final rect = Rect.fromLTWH(
          plot.left +
              slot * labelIndex +
              (slot - groupWidth) / 2 +
              barWidth * seriesIndex,
          plot.bottom - barHeight,
          math.max(1, barWidth - 2),
          barHeight,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)),
          Paint()..color = Color(series[seriesIndex].color),
        );
      }
      _paintLabel(
        canvas,
        data.labels[labelIndex],
        Offset(plot.left + slot * (labelIndex + .5), plot.bottom + 5),
        slot,
      );
    }
  }

  void _paintLines(Canvas canvas, Size size) {
    const left = 38.0;
    const right = 8.0;
    const top = 10.0;
    const bottom = 52.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      math.max(left + 1, size.width - right),
      math.max(top + 1, size.height - bottom),
    );
    final series = _series.where((item) => item.values.isNotEmpty).toList();
    if (series.isEmpty) return;
    final maxValue = series
        .expand((item) => item.values)
        .fold<double>(0, math.max);
    final scale = maxValue == 0 ? 1.0 : maxValue * 1.1;
    _paintAxes(canvas, plot, scale);
    final slot = plot.width / math.max(1, data.labels.length - 1);
    for (final item in series) {
      final values = item.values;
      if (values.isEmpty) continue;
      final points = <Offset>[
        for (var index = 0; index < values.length; index++)
          Offset(
            data.labels.length == 1 ? plot.center.dx : plot.left + slot * index,
            plot.bottom - values[index] / scale * plot.height,
          ),
      ];
      if (points.length > 1) {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = Color(item.color)
            ..strokeWidth = 2.5
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
      }
      for (final point in points) {
        canvas.drawCircle(point, 3.5, Paint()..color = Color(item.color));
      }
    }
    for (var index = 0; index < data.labels.length; index++) {
      final x = data.labels.length == 1
          ? plot.center.dx
          : plot.left + slot * index;
      _paintLabel(canvas, data.labels[index], Offset(x, plot.bottom + 7), 70);
    }
  }

  void _paintRadar(Canvas canvas, Size size) {
    final count = math.min(data.labels.length, data.values.length);
    if (count == 0) return;
    final labels = data.labels.take(count).toList(growable: false);
    final values = data.values.take(count).toList(growable: false);
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.max(8, math.min(size.width * .32, size.height * .36));
    final maxValue = values.fold<double>(0, math.max);
    final scale = maxValue == 0 ? 1.0 : maxValue;
    final gridPaint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var ring = 1; ring <= 4; ring++) {
      final path = Path();
      for (var index = 0; index < count; index++) {
        final angle = -math.pi / 2 + 2 * math.pi * index / count;
        final point =
            center +
            Offset(math.cos(angle), math.sin(angle)) * (radius * ring / 4);
        if (index == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }
    final dataPath = Path();
    for (var index = 0; index < count; index++) {
      final angle = -math.pi / 2 + 2 * math.pi * index / count;
      final point =
          center +
          Offset(math.cos(angle), math.sin(angle)) *
              (radius * values[index] / scale);
      if (index == 0) {
        dataPath.moveTo(point.dx, point.dy);
      } else {
        dataPath.lineTo(point.dx, point.dy);
      }
      _paintLabel(
        canvas,
        labels[index],
        center + Offset(math.cos(angle), math.sin(angle)) * (radius + 18),
        90,
      );
    }
    dataPath.close();
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = AppColors.accent.withValues(alpha: .25)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  void _paintDoughnut(Canvas canvas, Size size) {
    final values = data.values.take(data.labels.length).toList();
    if (values.isEmpty) return;
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return;
    final diameter = math.min(size.height * .84, size.width * .82);
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: diameter,
      height: diameter,
    );
    const colors = [0xFFEF3030, 0xFF81C995, 0xFFF5AE4E, 0xFF4285F4];
    var startAngle = -math.pi / 2;
    for (var index = 0; index < values.length; index++) {
      final sweep = values[index] / total * 2 * math.pi;
      canvas.drawArc(
        rect,
        startAngle,
        sweep,
        false,
        Paint()
          ..color = Color(colors[index % colors.length])
          ..style = PaintingStyle.stroke
          ..strokeWidth = diameter * .22
          ..strokeCap = StrokeCap.butt,
      );
      startAngle += sweep;
    }
  }

  void _paintAxes(Canvas canvas, Rect plot, double maxValue) {
    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var step = 0; step <= 4; step++) {
      final y = plot.bottom - plot.height * step / 4;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      _paintLabel(
        canvas,
        '${(maxValue * step / 4).round()}',
        Offset(plot.left - 10, y),
        28,
      );
    }
    canvas.drawLine(
      Offset(plot.left, plot.top),
      Offset(plot.left, plot.bottom),
      Paint()
        ..color = AppColors.textSecondary
        ..strokeWidth = 1.2,
    );
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      Paint()
        ..color = AppColors.textSecondary
        ..strokeWidth = 1.2,
    );
  }

  void _paintLabel(Canvas canvas, String text, Offset center, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: textDirection,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, Offset(center.dx - painter.width / 2, center.dy));
  }

  @override
  bool shouldRepaint(covariant _DocumentChartPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.type != type ||
      oldDelegate.textDirection != textDirection;
}
