import 'package:flutter/material.dart';

class ChartFilter extends StatelessWidget {
  const ChartFilter({
    super.key,
    required this.year,
    required this.onYearChanged,
    required this.month,
    required this.onMonthChanged,
    required this.years,
    this.showMonth = true,
  });

  final int year;
  final ValueChanged<int> onYearChanged;
  final String month;
  final ValueChanged<String> onMonthChanged;
  final List<int> years;
  final bool showMonth;

  static const months = [
    'All months',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 8,
    children: [
      DropdownButton<int>(
        value: year,
        items: years
            .map((item) => DropdownMenuItem(value: item, child: Text('$item')))
            .toList(),
        onChanged: (value) {
          if (value != null) onYearChanged(value);
        },
      ),
      if (showMonth)
        DropdownButton<String>(
          value: month,
          items: months
              .map((item) => DropdownMenuItem(value: item, child: Text(item)))
              .toList(),
          onChanged: (value) {
            if (value != null) onMonthChanged(value);
          },
        ),
    ],
  );
}
