import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class AppSegmentedButton<T> extends StatelessWidget {
  const AppSegmentedButton({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
  });

  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>> onSelectionChanged;

  static final _style = ButtonStyle(
    visualDensity: VisualDensity.compact,
    minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? AppColors.accent
          : Colors.white,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? Colors.white
          : AppColors.textPrimary,
    ),
    overlayColor: WidgetStatePropertyAll(
      AppColors.accent.withValues(alpha: 0.08),
    ),
    side: WidgetStateProperty.resolveWith(
      (states) => BorderSide(
        color: states.contains(WidgetState.selected)
            ? AppColors.accent
            : AppColors.border,
      ),
    ),
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    style: _style,
    showSelectedIcon: true,
    segments: segments,
    selected: selected,
    onSelectionChanged: onSelectionChanged,
  );
}
