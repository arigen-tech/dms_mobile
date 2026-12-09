import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../screens/graph_details/graph_detail_screen.dart';
import '../../services/dashboard_service.dart';
import '../common/app_segmented_button.dart';
import 'dashboard_header.dart';
import 'graphs_dashboard.dart';
import 'numbers_dashboard.dart';

class DashboardContent extends StatefulWidget {
  const DashboardContent({
    super.key,
    required this.user,
    required this.role,
    this.allowedMenuUrls = const {},
    this.graphBottomNavigationBar,
  });
  final UserModel user;
  final UserRole role;
  final Set<String> allowedMenuUrls;
  final Widget? graphBottomNavigationBar;

  @override
  State<DashboardContent> createState() => _DashboardContentState();
}

class _DashboardContentState extends State<DashboardContent> {
  bool _showNumbers = true;
  final _service = const DashboardService();
  final _apiService = ApiService();
  DashboardCounts? _counts;
  String? _error;
  bool _isLoading = true;
  List<GraphData> _apiGraphs = const [];
  List<int> _availableYears = const [];
  String? _graphError;
  bool _isLoadingGraphs = false;
  final Map<String, Future<String>> _translations = {};

  @override
  void initState() {
    super.initState();
    _loadCounts();
    if (widget.role != UserRole.user) {
      _loadDashboardGraphs(DateTime.now().year);
    }
  }

  @override
  void didUpdateWidget(covariant DashboardContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.role != widget.role || oldWidget.user.id != widget.user.id) {
      _graphRequestId++;
      _countRequestId++;
      _counts = null;
      _apiGraphs = const [];
      _availableYears = const [];
      _error = null;
      _graphError = null;
      _isLoading = true;
      _isLoadingGraphs = widget.role != UserRole.user;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadCounts();
        if (widget.role != UserRole.user) {
          _loadDashboardGraphs(DateTime.now().year);
        }
      });
    }
  }

  int _graphRequestId = 0;
  int _countRequestId = 0;

  @override
  void dispose() {
    _apiService.close();
    super.dispose();
  }

  Future<void> _loadCounts() async {
    final requestId = ++_countRequestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final counts = await _apiService.getDashboardCounts(user: widget.user);
      if (!mounted || requestId != _countRequestId) return;
      setState(() {
        _counts = counts;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || requestId != _countRequestId) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadDashboardGraphs(int year) async {
    final requestId = ++_graphRequestId;
    setState(() {
      _isLoadingGraphs = true;
      _graphError = null;
    });
    try {
      final data = await _apiService.getDashboardGraphsData(
        user: widget.user,
        year: year,
      );
      if (!mounted || requestId != _graphRequestId) return;
      setState(() {
        _apiGraphs = data.graphs;
        _availableYears = data.availableYears;
        _isLoadingGraphs = false;
      });
    } on ApiException catch (error) {
      if (!mounted || requestId != _graphRequestId) return;
      setState(() {
        _graphError = error.message;
        _isLoadingGraphs = false;
      });
    }
  }

  Future<String> _translate(String text) => _translations.putIfAbsent(
    text,
    () => _apiService.translateText(
      text: text,
      targetLanguage: widget.user.languageCode,
    ),
  );

  void _openGraph(GraphData graph) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => GraphDetailScreen(
        graph: graph,
        years: _availableYears,
        bottomNavigationBar: widget.graphBottomNavigationBar,
        onYearChanged: widget.role != UserRole.user
            ? (year) async {
                final data = await _apiService.getDashboardGraphsData(
                  user: widget.user,
                  year: year,
                );
                if (!mounted) return null;
                setState(() {
                  _apiGraphs = data.graphs;
                  _availableYears = data.availableYears;
                });
                final index = switch (graph.chartType) {
                  GraphChartType.bar => 0,
                  GraphChartType.line => 1,
                  GraphChartType.radar => 2,
                  GraphChartType.doughnut => 3,
                };
                return data.graphs.length > index ? data.graphs[index] : null;
              }
            : null,
      ),
    ),
  );

  void _openMetric(DashboardMetric metric) {
    final graphs = _service.graphsFor(widget.role, _counts!);
    if (graphs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No chart data is available from the API.'),
        ),
      );
      return;
    }
    final graph = graphs.first;
    _openGraph(graph);
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final metrics = _counts == null
        ? const <DashboardMetric>[]
        : _service.metricsFor(widget.role, _counts!);
    final graphs = widget.role != UserRole.user
        ? _apiGraphs
        : _counts == null
        ? const <GraphData>[]
        : _service.graphsFor(widget.role, _counts!);
    return ColoredBox(
      color: AppColors.background,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DashboardHeader(user: widget.user),
                if (isMobile) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Overview',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: _viewSelector()),
                ] else ...[
                  const SizedBox(height: 30),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Overview',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      _viewSelector(),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  _dashboardError(context)
                else if (_showNumbers)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) => Opacity(
                      opacity: value,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - value)),
                        child: child,
                      ),
                    ),
                    child: NumbersDashboard(
                      metrics: metrics,
                      onMetricTap: _openMetric,
                      languageCode: widget.user.languageCode,
                      translate: _translate,
                    ),
                  )
                else if (_isLoadingGraphs)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_graphError != null)
                  _graphErrorCard(context)
                else if (graphs.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'The dashboard API did not return chart data for this view.',
                      ),
                    ),
                  )
                else
                  GraphsDashboard(graphs: graphs, onGraphTap: _openGraph),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _viewSelector() => AppSegmentedButton<bool>(
    segments: const [
      ButtonSegment(value: true, label: Text('Numbers')),
      ButtonSegment(value: false, label: Text('Graphs')),
    ],
    selected: {_showNumbers},
    onSelectionChanged: (value) => setState(() => _showNumbers = value.first),
  );

  Widget _dashboardError(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Dashboard counts could not be loaded.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SelectableText(
            _error!,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loadCounts,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );

  Widget _graphErrorCard(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Dashboard charts could not be loaded.'),
          const SizedBox(height: 8),
          SelectableText(_graphError!),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _loadDashboardGraphs(DateTime.now().year),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
