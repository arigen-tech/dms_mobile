import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/dashboard_model.dart';
import '../../widgets/charts/chart_filter.dart';
import '../../widgets/charts/document_chart.dart';
import '../../widgets/common/dms_app_bar.dart';

class GraphDetailScreen extends StatefulWidget {
  const GraphDetailScreen({
    super.key,
    required this.graph,
    this.onYearChanged,
    this.years = const [],
    this.bottomNavigationBar,
  });
  final GraphData graph;
  final Future<GraphData?> Function(int year)? onYearChanged;
  final List<int> years;
  final Widget? bottomNavigationBar;

  @override
  State<GraphDetailScreen> createState() => _GraphDetailScreenState();
}

class _GraphDetailScreenState extends State<GraphDetailScreen> {
  late int _year;
  String _month = 'All months';
  late GraphChartType _chartType;
  late GraphData _graph;
  bool _isLoading = false;
  String? _error;
  bool _showBreakdown = false;

  @override
  void initState() {
    super.initState();
    _year = widget.graph.year ?? DateTime.now().year;
    _graph = widget.graph;
    _chartType = widget.graph.chartType;
  }

  Future<void> _changeYear(int year) async {
    setState(() {
      _year = year;
      _error = null;
    });
    final loadForYear = widget.onYearChanged;
    if (loadForYear == null) return;
    setState(() => _isLoading = true);
    try {
      final graph = await loadForYear(year);
      if (!mounted) return;
      if (graph == null) {
        setState(() {
          _error = 'No chart data was returned for $_year.';
          _isLoading = false;
        });
        return;
      }
      setState(() {
        _graph = graph;
        _isLoading = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final graph = _filteredGraph();
    final values = graph.series.isEmpty
        ? graph.values
        : graph.series.expand((series) => series.values).toList();
    final total = values.fold<double>(0, (a, b) => a + b);
    final max = values.isEmpty ? 1.0 : values.reduce((a, b) => a > b ? a : b);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: DmsAppBar(
        title: _titleCase(graph.title),
        toolbarHeight: 64,
        titleMaxLines: 2,
      ),
      bottomNavigationBar: widget.bottomNavigationBar,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            color: Colors.white,
            elevation: 0,
            shape: _cardShape,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Filters',
                    style: TextStyle(
                      color: Color(0xFF204A72),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final showMonth = graph.title.startsWith('Monthly ');
                      final count = showMonth ? 3 : 2;
                      final fieldWidth =
                          (constraints.maxWidth - 8 * (count - 1)) / count;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          SizedBox(
                            width: fieldWidth,
                            child: _compactDropdown<int>(
                              value: _year,
                              items: [
                                for (final year in _filterYears)
                                  DropdownMenuItem(
                                    value: year,
                                    child: Text('$year'),
                                  ),
                              ],
                              onChanged: widget.onYearChanged == null
                                  ? null
                                  : (value) {
                                      if (value != null) _changeYear(value);
                                    },
                            ),
                          ),
                          if (showMonth)
                            SizedBox(
                              width: fieldWidth,
                              child: _compactDropdown<String>(
                                value: _month,
                                items: [
                                  for (final month in ChartFilter.months)
                                    DropdownMenuItem(
                                      value: month,
                                      child: Text(month),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() => _month = value);
                                  }
                                },
                              ),
                            ),
                          SizedBox(
                            width: fieldWidth,
                            child: _compactDropdown<GraphChartType>(
                              value: _chartType,
                              items: const [
                                DropdownMenuItem(
                                  value: GraphChartType.bar,
                                  child: Text('Bar chart'),
                                ),
                                DropdownMenuItem(
                                  value: GraphChartType.line,
                                  child: Text('Line chart'),
                                ),
                                DropdownMenuItem(
                                  value: GraphChartType.radar,
                                  child: Text('Radar chart'),
                                ),
                                DropdownMenuItem(
                                  value: GraphChartType.doughnut,
                                  child: Text('Doughnut chart'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _chartType = value);
                                }
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Card(
            color: Colors.white,
            elevation: 0,
            shape: _cardShape,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  DocumentChart(data: graph, type: _chartType, height: 270),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: DocumentChartLegend(data: graph),
                  ),
                ],
              ),
            ),
          ),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Card(
              color: Colors.white,
              elevation: 0,
              shape: _cardShape,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!),
              ),
            ),
          const SizedBox(height: 14),
          Card(
            color: Colors.white,
            elevation: 0,
            shape: _cardShape,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Summary $_year $_month',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      text: 'Total ${graph.unit.toLowerCase()}: ',
                      children: [
                        TextSpan(
                          text: '${total.round()}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      text: 'Highest value: ',
                      children: [
                        TextSpan(
                          text: '${max.round()}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14),
                  ),
                  const Divider(height: 22),
                  InkWell(
                    onTap: () =>
                        setState(() => _showBreakdown = !_showBreakdown),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Breakdown',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(
                          _showBreakdown
                              ? Icons.expand_less
                              : Icons.expand_more,
                          size: 20,
                          color: const Color(0xFF64748B),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Insight: Compare the top category with the overall trend to spot workload changes.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14),
                  ),
                  if (_showBreakdown) ..._breakdownRows(graph),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
    side: BorderSide(color: Color(0xFFE2E6EF)),
  );

  Widget _compactDropdown<T>({
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?>? onChanged,
  }) => Container(
    height: 32,
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFD5D9E0)),
      borderRadius: BorderRadius.circular(4),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        iconSize: 18,
        style: const TextStyle(color: Color(0xFF242424), fontSize: 14),
        items: items,
        onChanged: onChanged,
      ),
    ),
  );

  List<Widget> _breakdownRows(GraphData graph) {
    if (graph.series.isEmpty) {
      return [
        for (var index = 0; index < graph.labels.length; index++)
          if (index < graph.values.length)
            _breakdownRow(graph.labels[index], graph.values[index]),
      ];
    }
    return [
      for (var index = 0; index < graph.labels.length; index++)
        for (final series in graph.series)
          if (index < series.values.length)
            _breakdownRow(
              '${graph.labels[index]} • ${series.name}',
              series.values[index],
            ),
    ];
  }

  Widget _breakdownRow(String label, double value) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
        Text(
          '${value.round()}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  String _titleCase(String value) => value
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');

  GraphData _filteredGraph() {
    if (_month == 'All months') return _graph;
    final index = _graph.labels.indexWhere(
      (label) => label.toLowerCase() == _month.toLowerCase(),
    );
    if (index < 0) {
      return GraphData(
        title: _graph.title,
        labels: const [],
        values: const [],
        unit: _graph.unit,
      );
    }
    return GraphData(
      title: _graph.title,
      labels: [_graph.labels[index]],
      values: _graph.values.isEmpty ? const [] : [_graph.values[index]],
      series: [
        for (final series in _graph.series)
          GraphSeries(
            name: series.name,
            values: [series.values[index]],
            color: series.color,
          ),
      ],
      chartType: _graph.chartType,
      unit: _graph.unit,
      year: _graph.year,
    );
  }

  List<int> get _filterYears {
    final years = [...widget.years];
    if (!years.contains(_year)) years.add(_year);
    years.sort();
    return years;
  }
}
