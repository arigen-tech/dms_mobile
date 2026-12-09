import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/centered_feedback.dart';
import '../../widgets/common/stat_card.dart';
import '../../widgets/dashboard/dashboard_header.dart';

/// Design tokens used across the archival screen.
class _C {
  static const bg = AppColors.background;
  static const surface = AppColors.surface;
  static const ink = AppColors.textPrimary;
  static const muted = AppColors.textSecondary;
  static const line = AppColors.border;
  static const accent = AppColors.primary;
  static const accentSoft = AppColors.accentLight;

  static const blue = AppColors.accent;
  static const green = Color(0xFF15803D);
  static const amber = Color(0xFFB45309);
  static const red = Color(0xFFB42318);
  static const slate = Color(0xFF475569);
}

class _StatusStyle {
  const _StatusStyle(this.fg, this.icon);
  final Color fg;
  final IconData icon;
  Color get bg => fg.withValues(alpha: 0.10);
}

_StatusStyle _statusStyle(String status) {
  final s = status.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (s.contains('fail') || s.contains('error')) {
    return const _StatusStyle(_C.red, Icons.error_outline);
  }
  if (s.contains('progress') || s.contains('running')) {
    return const _StatusStyle(_C.amber, Icons.autorenew);
  }
  if (s.contains('wait') || s.contains('pending') || s.contains('queue')) {
    return const _StatusStyle(_C.blue, Icons.schedule);
  }
  if (s.contains('archiv') || s.contains('complete') || s.contains('success')) {
    return const _StatusStyle(_C.green, Icons.check_circle_outline);
  }
  return const _StatusStyle(_C.slate, Icons.circle_outlined);
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    if (status == '-' || status.isEmpty) {
      return const Text('-', style: TextStyle(color: _C.muted));
    }
    final style = _statusStyle(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: style.fg),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              color: style.fg,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat {
  const _Stat(this.label, this.value, this.icon, this.color, {this.percent});
  final String label;
  final int? value;
  final IconData icon;
  final Color color;
  final bool? percent;
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.stat);
  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    final isPercent = stat.percent == true;
    final value = stat.value ?? 0;
    return StatCard(
      key: ValueKey('archival-stat-${stat.label}'),
      metric: DashboardMetric(
        stat.label,
        value,
        stat.icon.codePoint.toString(),
        stat.color.toARGB32(),
      ),
      iconOverride: stat.icon,
      valueSuffix: isPercent ? '%' : '',
      progressValue: isPercent ? value / 100 : null,
    );
  }
}

class ArchivalScreen extends StatefulWidget {
  const ArchivalScreen({
    super.key,
    required this.user,
    required this.apiService,
  });

  final UserModel user;
  final ApiService apiService;

  @override
  State<ArchivalScreen> createState() => _ArchivalScreenState();
}

class _ArchivalScreenState extends State<ArchivalScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _isLoading = true;
  String? _error;
  final Map<String, int> _counts = {};

  List<Map<String, dynamic>> _restoreFiles = const [];
  List<Map<String, dynamic>> _policies = const [];
  List<Map<String, dynamic>> _branches = const [];
  List<Map<String, dynamic>> _departments = const [];
  List<Map<String, dynamic>> _categories = const [];
  DashboardCounts? _dashboardCounts;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _policySearchController = TextEditingController();
  final TextEditingController _restoreSearchController =
      TextEditingController();
  bool _showPolicySearch = false;
  String _branchFilter = '';
  String _departmentFilter = '';
  String _statusFilter = '';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _searchController.dispose();
    _policySearchController.dispose();
    _restoreSearchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final activeUser = await widget.apiService.getActiveRole(
        user: widget.user,
      );
      final results = await Future.wait<Object>([
        widget.apiService.getArchivalCounts(user: activeUser),
        widget.apiService.getRetentionPolicies(user: activeUser),
        widget.apiService.getAllRetentionPolicies(user: activeUser),
        widget.apiService.getDashboardCounts(user: activeUser),
        widget.apiService.getAllBranches(user: activeUser),
        widget.apiService.getDepartments(user: activeUser),
        widget.apiService.getAllCategories(user: activeUser),
      ]);

      final archival = results[0] as Map<String, dynamic>;
      final restoreFiles = results[1] as List<Map<String, dynamic>>;
      final policies = results[2] as List<Map<String, dynamic>>;
      final counts = <String, int>{};
      _collectCounts(archival, counts);
      if (!mounted) return;
      setState(() {
        _counts
          ..clear()
          ..addAll(counts);
        _restoreFiles = restoreFiles;
        _policies = policies;
        _dashboardCounts = results[3] as DashboardCounts;
        _branches = results[4] as List<Map<String, dynamic>>;
        _departments = results[5] as List<Map<String, dynamic>>;
        _categories = results[6] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _collectCounts(dynamic value, Map<String, int> counts) {
    if (value is Map) {
      for (final entry in value.entries) {
        if (entry.value is num) {
          counts[_labelForKey(entry.key.toString())] = (entry.value as num)
              .round();
        } else {
          final parsed = int.tryParse(entry.value?.toString() ?? '');
          if (parsed != null) {
            counts[_labelForKey(entry.key.toString())] = parsed;
          } else {
            _collectCounts(entry.value, counts);
          }
        }
      }
    } else if (value is List) {
      for (final item in value) {
        _collectCounts(item, counts);
      }
    }
  }

  String _labelForKey(String key) {
    final words = key
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match[1]} ${match[2]}',
        )
        .trim();
    if (words.isEmpty) return key;
    return words
        .split(RegExp(r'\s+'))
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }

  int? _countFor(List<String> aliases) {
    for (final alias in aliases) {
      for (final entry in _counts.entries) {
        if (_normalize(entry.key) == _normalize(alias)) return entry.value;
      }
    }
    if (_dashboardCounts != null) {
      for (final alias in aliases) {
        final value = _dashboardCounts!.count(alias);
        if (value != null) return value;
      }
    }
    return null;
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<void> _restore(Map<String, dynamic> row) async {
    final id = _restoreJobId(row);
    if (id == null) {
      _showMessage('This row does not include a valid restore ID.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        icon: const Icon(Icons.restore, color: _C.accent, size: 28),
        title: const Text('Restore this archive?'),
        content: Text(
          'All files in "${_policyName(row)}" will be restored from the archive.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _C.accent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.apiService.restoreArchivedDocument(
        user: widget.user,
        documentId: id,
      );
      if (!mounted) return;
      _showMessage('Document restored successfully.', isError: false);
      await _load();
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  void _showMessage(String message, {bool isError = true}) {
    showCenteredFeedback(context, message: message, isError: isError);
  }

  int? _rowId(Map<String, dynamic> row) {
    for (final key in row.keys) {
      final normalized = _normalize(key);
      if (normalized == 'id' ||
          normalized == 'policyid' ||
          normalized == 'documentid' ||
          normalized == 'documentheaderid') {
        final id = int.tryParse(row[key]?.toString() ?? '');
        if (id != null) return id;
      }
    }
    for (final value in row.values) {
      if (value is Map) {
        final nested = _rowId(Map<String, dynamic>.from(value));
        if (nested != null) return nested;
      }
    }
    return null;
  }

  int? _restoreJobId(Map<String, dynamic> row) {
    for (final key in const ['archiveJobId', 'archiveId', 'jobId', 'id']) {
      for (final entry in row.entries) {
        if (_normalize(entry.key) == _normalize(key)) {
          final id = int.tryParse(entry.value?.toString() ?? '');
          if (id != null && id > 0) return id;
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Shared UI helpers
  // ---------------------------------------------------------------------------

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    IconData? icon,
    Widget? suffix,
  }) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon, size: 20),
      suffixIcon: suffix,
      isDense: true,
      filled: true,
      fillColor: _C.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: border(_C.line),
      border: border(_C.line),
      focusedBorder: border(_C.accent, 1.6),
    );
  }

  Widget _surface({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _sectionHeader(String title, {String? subtitle, Widget? trailing}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _C.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: _C.muted, fontSize: 14),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: _C.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: _C.accent),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                color: _C.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _C.muted),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Screen
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _C.bg,
      child: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: _C.surface,
              border: Border(bottom: BorderSide(color: _C.line)),
            ),
            child: TabBar(
              controller: _tabs,
              labelColor: _C.accent,
              unselectedLabelColor: _C.muted,
              indicatorColor: _C.accent,
              indicatorWeight: 3,
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
              tabs: const [
                Tab(
                  height: 52,
                  icon: Icon(Icons.dashboard_outlined, size: 20),
                  iconMargin: EdgeInsets.only(bottom: 2),
                  text: 'Dashboard',
                ),
                Tab(
                  height: 52,
                  icon: Icon(Icons.restore_page_outlined, size: 20),
                  iconMargin: EdgeInsets.only(bottom: 2),
                  text: 'Restore files',
                ),
                Tab(
                  height: 52,
                  icon: Icon(Icons.policy_outlined, size: 20),
                  iconMargin: EdgeInsets.only(bottom: 2),
                  text: 'Policy',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                RefreshIndicator(
                  color: _C.accent,
                  onRefresh: _load,
                  child: _dashboard(),
                ),
                RefreshIndicator(
                  color: _C.accent,
                  onRefresh: _load,
                  child: _restoreFilesView(),
                ),
                RefreshIndicator(
                  color: _C.accent,
                  onRefresh: _load,
                  child: _policyView(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Dashboard
  // ---------------------------------------------------------------------------

  Widget _statGrid(List<_Stat> stats) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 560
            ? 3
            : 2;
        const spacing = 12.0;
        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
        final baseHeight = (cardWidth * .48).clamp(132.0, 156.0);
        final cardHeight = (baseHeight + (textScale - 1).clamp(0.0, 2.0) * 60)
            .toDouble();
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: stats.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: cardHeight,
          ),
          itemBuilder: (context, index) => _StatTile(stats[index]),
        );
      },
    );
  }

  Widget _dashboard() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _C.accent));
    }
    if (_error != null) return _errorView();

    final policyStats = [
      _Stat(
        'Total policies',
        _countFor(const ['totalpolicy', 'totalpolicies', 'policycount']),
        Icons.policy_outlined,
        _C.blue,
      ),
      _Stat(
        'Archived',
        _countFor(const [
          'archivedpolicy',
          'archivedpolicies',
          'completedpolicy',
        ]),
        Icons.inventory_2_outlined,
        _C.green,
      ),
      _Stat(
        'In progress',
        _countFor(const ['inprogresspolicy', 'inprogresspolicies']),
        Icons.autorenew,
        _C.amber,
      ),
      _Stat(
        'Waiting',
        _countFor(const ['waitingpolicy', 'waitingpolicies']),
        Icons.schedule,
        _C.slate,
      ),
      _Stat(
        'Failed',
        _countFor(const ['failedpolicy', 'failedpolicies']),
        Icons.error_outline,
        _C.red,
      ),
    ];
    final fileStats = [
      _Stat(
        'Total files',
        _countFor(const ['totalfile', 'totalfiles', 'filecount']),
        Icons.folder_copy_outlined,
        _C.blue,
      ),
      _Stat(
        'Archived files',
        _countFor(const ['archivedfile', 'archivedfiles']),
        Icons.archive_outlined,
        _C.green,
      ),
      _Stat(
        'In progress',
        _countFor(const ['inprogressfile', 'inprogressfiles']),
        Icons.autorenew,
        _C.amber,
      ),
      _Stat(
        'Failed files',
        _countFor(const ['failedfile', 'failedfiles']),
        Icons.error_outline,
        _C.red,
      ),
      _Stat(
        'Archived share',
        _countFor(const ['archivedpercentage', 'archivepercentage']),
        Icons.pie_chart_outline,
        _C.accent,
        percent: true,
      ),
    ];

    final filtered = _filteredPolicies;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DashboardHeader(user: widget.user),
                SizedBox(
                  height: MediaQuery.sizeOf(context).width < 600 ? 12 : 30,
                ),
                Text(
                  'Overview',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                _sectionHeader('Policies'),
                const SizedBox(height: 10),
                _statGrid(policyStats),
                const SizedBox(height: 22),
                _sectionHeader('Files'),
                const SizedBox(height: 10),
                _statGrid(fileStats),
                const SizedBox(height: 24),
                _sectionHeader(
                  'Archive policies',
                  subtitle: 'Showing ${filtered.length} of ${_policies.length}',
                ),
                const SizedBox(height: 10),
                _dashboardFilters(),
                const SizedBox(height: 12),
                _policyTable(filtered, showRestore: false, showEdit: false),
              ],
            ),
          ),
        ),
      ],
    );
  }

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _branchFilter.isNotEmpty ||
      _departmentFilter.isNotEmpty ||
      _statusFilter.isNotEmpty;

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _branchFilter = '';
      _departmentFilter = '';
      _statusFilter = '';
    });
  }

  Widget _dashboardFilters() {
    final branches = _uniqueText(_branches, const [
      'branchName',
      'branchMasterName',
      'name',
      'branch',
    ]);
    final departments = _uniqueText(_departments, const [
      'departmentName',
      'departmentMasterName',
      'name',
      'department',
    ]);
    final statuses = _uniqueText(_policies, const [
      'archiveStatus',
      'status',
      'policyStatus',
    ]);
    return _surface(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mobile = constraints.maxWidth < 700;
          final search = TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: _fieldDecoration(
              label: 'Search',
              hint: 'Search archive policy',
              icon: Icons.search,
              suffix: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(_searchController.clear),
                    ),
            ),
          );
          final dropdowns = [
            _filterDropdown(
              'Branch',
              branches,
              _branchFilter,
              (value) => setState(() => _branchFilter = value),
            ),
            _filterDropdown(
              'Department',
              departments,
              _departmentFilter,
              (value) => setState(() => _departmentFilter = value),
            ),
            _filterDropdown(
              'Status',
              statuses,
              _statusFilter,
              (value) => setState(() => _statusFilter = value),
            ),
          ];
          final clear = _hasActiveFilters
              ? TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                  label: const Text('Clear filters'),
                  style: TextButton.styleFrom(foregroundColor: _C.accent),
                )
              : null;
          if (mobile) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                search,
                const SizedBox(height: 10),
                for (final dropdown in dropdowns) ...[
                  dropdown,
                  const SizedBox(height: 10),
                ],
                ?clear,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(flex: 2, child: search),
                  const SizedBox(width: 10),
                  for (var index = 0; index < dropdowns.length; index++) ...[
                    Expanded(child: dropdowns[index]),
                    if (index != dropdowns.length - 1)
                      const SizedBox(width: 10),
                  ],
                ],
              ),
              if (clear != null) ...[const SizedBox(height: 6), clear],
            ],
          );
        },
      ),
    );
  }

  Widget _filterDropdown(
    String label,
    List<String> options,
    String selectedValue,
    ValueChanged<String> onChanged,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('archival-filter-${label.toLowerCase()}'),
    initialValue: selectedValue,
    isExpanded: true,
    decoration: _fieldDecoration(label: label, hint: 'Select $label'),
    items: [
      DropdownMenuItem(value: '', child: Text('All $label')),
      for (final option in options)
        DropdownMenuItem(
          value: option,
          child: Text(option, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (value) => onChanged(value ?? ''),
  );

  // ---------------------------------------------------------------------------
  // Restore files
  // ---------------------------------------------------------------------------

  Widget _restoreFilesView() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _C.accent));
    }
    if (_error != null) return _errorView();
    if (_restoreFiles.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _emptyState(
            icon: Icons.inventory_2_outlined,
            title: 'No archive jobs yet',
            message: 'Archived files will appear here once a policy has run.',
          ),
        ],
      );
    }
    final query = _restoreSearchController.text.trim().toLowerCase();
    final visibleJobs = _restoreFiles
        .where((job) {
          if (query.isEmpty) return true;
          return job.entries.any(
            (entry) => entry.value.toString().toLowerCase().contains(query),
          );
        })
        .toList(growable: false);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        _sectionHeader(
          'Archive jobs',
          subtitle: query.isEmpty
              ? '${_restoreFiles.length} jobs available to restore'
              : '${visibleJobs.length} of ${_restoreFiles.length} jobs match',
          trailing: IconButton.outlined(
            tooltip: 'Refresh archive jobs',
            onPressed: _isLoading ? null : _load,
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _restoreSearchController,
          onChanged: (_) => setState(() {}),
          decoration: _fieldDecoration(
            label: 'Find archive job',
            hint: 'Search by job ID or archive name',
            icon: Icons.search,
            suffix: _restoreSearchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(_restoreSearchController.clear),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        if (visibleJobs.isEmpty)
          _surface(
            child: _emptyState(
              icon: Icons.search_off,
              title: 'No matching jobs',
              message: 'Try a different job ID or archive name.',
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              final columns = constraints.maxWidth >= 1000
                  ? 3
                  : constraints.maxWidth >= 680
                  ? 2
                  : 1;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final job in visibleJobs)
                    SizedBox(width: width, child: _restoreJobCard(job)),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _restoreJobCard(Map<String, dynamic> job) {
    final id = _restoreJobId(job);
    final archiveDateTime = _policyText(job, const ['archivalDateTime']);
    final status = _policyText(job, const ['archiveStatus', 'status']) ?? '-';
    return _surface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _C.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: _C.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _policyName(job),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _C.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Job #${id ?? '-'}',
                      style: const TextStyle(color: _C.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusChip(status),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _C.line),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            children: [
              _policyDetail(
                'Files',
                _policyText(job, const ['totalFiles', 'totalDocuments']) ?? '0',
              ),
              if (archiveDateTime != null)
                _policyDetail('Archived on', archiveDateTime),
              _policyDetail(
                'Branch',
                _policyText(job, const ['branchName', 'branch']) ?? 'All',
              ),
              _policyDetail(
                'Department',
                _policyText(job, const ['departmentName', 'department']) ??
                    'All',
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _C.accent,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: id == null ? null : () => _restore(job),
              icon: const Icon(Icons.restore, size: 18),
              label: const Text('Restore'),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Policy
  // ---------------------------------------------------------------------------

  Widget _policyView() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _C.accent));
    }
    if (_error != null) return _errorView();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        _sectionHeader(
          'Retention policies',
          subtitle: '${_policies.length} policies configured',
          trailing: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _C.accent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _showAddPolicy,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add policy'),
          ),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('archival-policy-search-toggle'),
            onPressed: () {
              setState(() {
                _showPolicySearch = !_showPolicySearch;
                if (!_showPolicySearch) _policySearchController.clear();
              });
            },
            icon: Icon(
              _showPolicySearch ? Icons.close : Icons.search,
              size: 18,
            ),
            label: Text(_showPolicySearch ? 'Close search' : 'Search policies'),
          ),
        ),
        if (_showPolicySearch) ...[
          TextField(
            key: const ValueKey('archival-policy-search'),
            controller: _policySearchController,
            onChanged: (_) => setState(() {}),
            decoration: _fieldDecoration(
              label: 'Search policies',
              hint: 'Search by policy name, branch, department, or status',
              icon: Icons.search,
              suffix: _policySearchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear policy search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(_policySearchController.clear),
                    ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _policyTable(_searchedPolicies, showRestore: false, showEdit: true),
      ],
    );
  }

  Widget _policyTable(
    List<Map<String, dynamic>> policies, {
    required bool showRestore,
    required bool showEdit,
  }) {
    if (policies.isEmpty) {
      return _surface(
        child: _emptyState(
          icon: Icons.policy_outlined,
          title: 'No policies found',
          message: showEdit && _policySearchController.text.trim().isNotEmpty
              ? 'No policies match your search.'
              : _hasActiveFilters && !showEdit
              ? 'No policy matches these filters.'
              : 'Add a retention policy to start archiving files.',
        ),
      );
    }
    return _surface(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 700) {
            return Column(
              children: [
                for (var i = 0; i < policies.length; i++)
                  _policyCard(
                    policies[i],
                    showRestore: showRestore,
                    showEdit: showEdit,
                    isLast: i == policies.length - 1,
                  ),
              ],
            );
          }
          const headStyle = TextStyle(
            color: _C.muted,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          );
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: const WidgetStatePropertyAll(_C.bg),
                headingTextStyle: headStyle,
                dataRowMinHeight: 58,
                dataRowMaxHeight: 64,
                dividerThickness: 1,
                columnSpacing: 28,
                horizontalMargin: 18,
                columns: [
                  DataColumn(label: Text(showRestore ? 'Job ID' : 'Policy ID')),
                  const DataColumn(label: Text('Policy name')),
                  const DataColumn(label: Text('Branch')),
                  const DataColumn(label: Text('Department')),
                  const DataColumn(label: Text('Status')),
                  const DataColumn(label: Text('Documents'), numeric: true),
                  if (showRestore || showEdit)
                    const DataColumn(label: Text('Action')),
                ],
                rows: [
                  for (final policy in policies)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            showRestore
                                ? '${_restoreJobId(policy) ?? '-'}'
                                : _policyText(policy, const [
                                        'policyId',
                                        'id',
                                        'jobId',
                                      ]) ??
                                      '-',
                            style: const TextStyle(color: _C.muted),
                          ),
                        ),
                        DataCell(
                          SizedBox(
                            width: 220,
                            child: Text(
                              _policyName(policy),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _C.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            _policyText(policy, const [
                                  'branchName',
                                  'branch',
                                ]) ??
                                'All',
                          ),
                        ),
                        DataCell(
                          Text(
                            _policyText(policy, const [
                                  'departmentName',
                                  'department',
                                ]) ??
                                'All',
                          ),
                        ),
                        DataCell(
                          _StatusChip(
                            _policyText(policy, const [
                                  'archiveStatus',
                                  'status',
                                  'policyStatus',
                                ]) ??
                                '-',
                          ),
                        ),
                        DataCell(
                          Text(
                            _policyText(policy, const [
                                  'totalFiles',
                                  'totalDocuments',
                                  'documentCount',
                                  'documents',
                                  'fileCount',
                                ]) ??
                                '-',
                          ),
                        ),
                        if (showRestore)
                          DataCell(
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _C.accent,
                              ),
                              onPressed: _restoreJobId(policy) == null
                                  ? null
                                  : () => _restore(policy),
                              child: const Text('Restore'),
                            ),
                          )
                        else if (showEdit)
                          DataCell(
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _C.accent,
                                side: const BorderSide(color: _C.line),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () => _showEditPolicy(policy),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Edit'),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _policyCard(
    Map<String, dynamic> policy, {
    required bool showRestore,
    required bool showEdit,
    required bool isLast,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: _C.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  _policyName(policy),
                  style: const TextStyle(
                    color: _C.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusChip(
                _policyText(policy, const [
                      'archiveStatus',
                      'status',
                      'policyStatus',
                    ]) ??
                    '-',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _policyDetail(
                showRestore ? 'Job ID' : 'Policy ID',
                showRestore
                    ? '${_restoreJobId(policy) ?? '-'}'
                    : _policyText(policy, const ['policyId', 'id', 'jobId']) ??
                          '-',
              ),
              _policyDetail(
                'Branch',
                _policyText(policy, const ['branchName', 'branch']) ?? 'All',
              ),
              _policyDetail(
                'Department',
                _policyText(policy, const ['departmentName', 'department']) ??
                    'All',
              ),
              _policyDetail(
                'Documents',
                _policyText(policy, const [
                      'totalFiles',
                      'totalDocuments',
                      'documentCount',
                      'documents',
                      'fileCount',
                    ]) ??
                    '-',
              ),
            ],
          ),
          if (showRestore || showEdit) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: showRestore
                  ? FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _C.accent),
                      onPressed: _restoreJobId(policy) == null
                          ? null
                          : () => _restore(policy),
                      child: const Text('Restore'),
                    )
                  : OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _C.accent,
                        side: const BorderSide(color: _C.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _showEditPolicy(policy),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _policyDetail(String label, String value) {
    return SizedBox(
      width: 130,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _C.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _C.ink, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _errorView() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 40),
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _C.red.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.cloud_off_outlined,
              color: _C.red,
              size: 28,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Could not load archival data',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _C.ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _error ?? 'Check your connection and try again.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _C.muted),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _C.accent),
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Try again'),
          ),
        ),
      ],
    );
  }

  List<Map<String, dynamic>> get _filteredPolicies {
    final query = _searchController.text.trim().toLowerCase();
    return _policies
        .where((policy) {
          final branch =
              _policyText(policy, const ['branchName', 'branch']) ?? '';
          final department =
              _policyText(policy, const ['departmentName', 'department']) ?? '';
          final status =
              _policyText(policy, const ['status', 'policyStatus']) ?? '';
          if (_branchFilter.isNotEmpty &&
              !branch.toLowerCase().contains(_branchFilter.toLowerCase())) {
            return false;
          }
          if (_departmentFilter.isNotEmpty &&
              !department.toLowerCase().contains(
                _departmentFilter.toLowerCase(),
              )) {
            return false;
          }
          if (_statusFilter.isNotEmpty &&
              !status.toLowerCase().contains(_statusFilter.toLowerCase())) {
            return false;
          }
          if (query.isEmpty) return true;
          return policy.values.join(' ').toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  List<Map<String, dynamic>> get _searchedPolicies {
    final query = _policySearchController.text.trim().toLowerCase();
    if (query.isEmpty) return _policies;
    return _policies
        .where(
          (policy) => policy.values.join(' ').toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  List<String> _uniqueText(List<Map<String, dynamic>> rows, List<String> keys) {
    return rows
        .map((row) => _policyText(row, keys))
        .whereType<String>()
        .toSet()
        .toList()
      ..sort();
  }

  String? _policyText(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      for (final entry in row.entries) {
        if (_normalize(entry.key.toString()) == _normalize(key)) {
          final value = entry.value?.toString().trim();
          if (value != null && value.isNotEmpty) return value;
        }
      }
    }
    return null;
  }

  String _policyName(Map<String, dynamic> policy) =>
      _policyText(policy, const [
        'policyName',
        'archiveName',
        'title',
        'name',
        'description',
        'fileName',
      ]) ??
      'Retention policy';

  Future<void> _showAddPolicy() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => _AddPolicyDialog(
        branches: _branches,
        departments: _departments,
        categories: _categories,
        existingPolicies: _policies,
        onSubmit: (policy) async {
          await widget.apiService.createRetentionPolicy(
            user: widget.user,
            policy: policy,
          );
        },
      ),
    );
    if (result == true) {
      await _load();
      if (mounted) {
        _showMessage('Retention policy created successfully.', isError: false);
      }
    }
  }

  Future<void> _showEditPolicy(Map<String, dynamic> policy) async {
    final id = _rowId(policy);
    if (id == null) {
      _showMessage('This policy does not include a valid ID.');
      return;
    }
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => _AddPolicyDialog(
        initialPolicy: policy,
        branches: _branches,
        departments: _departments,
        categories: _categories,
        existingPolicies: _policies,
        onSubmit: (updatedPolicy) async {
          await widget.apiService.updateRetentionPolicy(
            user: widget.user,
            policyId: id,
            policy: updatedPolicy,
          );
        },
      ),
    );
    if (result == true) {
      await _load();
      if (mounted) {
        _showMessage('Retention policy updated successfully.', isError: false);
      }
    }
  }
}

// -----------------------------------------------------------------------------
// Add / edit policy dialog
// -----------------------------------------------------------------------------

class _AddPolicyDialog extends StatefulWidget {
  const _AddPolicyDialog({
    required this.branches,
    required this.departments,
    required this.categories,
    required this.existingPolicies,
    required this.onSubmit,
    this.initialPolicy,
  });

  final List<Map<String, dynamic>> branches;
  final List<Map<String, dynamic>> departments;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> existingPolicies;
  final Future<void> Function(Map<String, dynamic> policy) onSubmit;
  final Map<String, dynamic>? initialPolicy;

  @override
  State<_AddPolicyDialog> createState() => _AddPolicyDialogState();
}

class _AddPolicyDialogState extends State<_AddPolicyDialog> {
  late final TextEditingController _description;
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  DateTime _retentionDate = DateTime.now();
  TimeOfDay _retentionTime = TimeOfDay.now();
  int? _branchId;
  int? _departmentId;
  int? _categoryId;
  String _policyType = 'FILE_RETENTION';
  bool _isActive = true;
  bool _isSaving = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final policy = widget.initialPolicy;
    if (policy == null) {
      final now = DateTime.now();
      _fromDate = DateTime(now.year, now.month, now.day);
      _toDate = _fromDate.add(const Duration(days: 1));
      _retentionDate = _toDate.add(const Duration(days: 1));
    }
    _description = TextEditingController(
      text: policy == null ? '' : _policyValue(policy, const ['description']),
    );
    if (policy != null) {
      final policyType = _policyValue(policy, const [
        'policyType',
      ]).toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
      _policyType = policyType.contains('DATA')
          ? 'DATA_RETENTION'
          : 'FILE_RETENTION';
      _branchId = _policyInt(policy, const ['branchId']);
      _departmentId = _policyInt(policy, const ['departmentId']);
      _categoryId = _policyInt(policy, const ['categoryId']);
      _isActive =
          policy['isActive'] == true ||
          policy['isActive']?.toString().toLowerCase() == 'true';
      _fromDate =
          _policyDate(policy, const ['fromdate', 'fromDate']) ?? DateTime.now();
      _toDate =
          _policyDate(policy, const ['todate', 'toDate']) ?? DateTime.now();
      _retentionDate =
          _policyDate(policy, const ['retentionDate']) ?? DateTime.now();
      final retentionTime = _policyValue(policy, const ['retentionTime']);
      final parts = retentionTime.split(':');
      if (parts.length >= 2) {
        _retentionTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 0,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    }
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String _policyValue(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      for (final entry in row.entries) {
        if (entry.key.toString().toLowerCase().replaceAll(
              RegExp(r'[^a-z0-9]'),
              '',
            ) ==
            key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')) {
          final value = entry.value?.toString().trim();
          if (value != null && value.isNotEmpty) return value;
        }
      }
    }
    return '';
  }

  int? _policyInt(Map<String, dynamic> row, List<String> keys) {
    final value = _policyValue(row, keys);
    return int.tryParse(value);
  }

  DateTime? _policyDate(Map<String, dynamic> row, List<String> keys) {
    final value = _policyValue(row, keys);
    if (value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  bool _overlapsExistingPolicy() {
    final editingId = _policyInt(widget.initialPolicy ?? const {}, const [
      'id',
      'policyId',
    ]);
    for (final policy in widget.existingPolicies) {
      final id = int.tryParse(
        _policyValue(policy, const ['id', 'policyId']).trim(),
      );
      if (editingId != null && id == editingId) continue;
      final status = _policyValue(policy, const [
        'status',
        'policyStatus',
      ]).toLowerCase();
      if (status.isNotEmpty &&
          status != 'waiting' &&
          status != 'inprogress' &&
          status != 'in-progress') {
        continue;
      }
      final existingFrom = _policyDate(policy, const ['fromdate', 'fromDate']);
      final existingTo = _policyDate(policy, const ['todate', 'toDate']);
      if (existingFrom == null || existingTo == null) continue;
      final overlaps =
          !_toDate.isBefore(existingFrom) && !_fromDate.isAfter(existingTo);
      if (overlaps) return true;
    }
    return false;
  }

  int? _id(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      for (final entry in row.entries) {
        final normalized = entry.key.toString().toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9]'),
          '',
        );
        if (normalized ==
            key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')) {
          return int.tryParse(entry.value?.toString() ?? '');
        }
      }
    }
    return null;
  }

  String? _name(Map<String, dynamic> row) {
    for (final key in const [
      'branchName',
      'departmentName',
      'categoryName',
      'name',
      'title',
    ]) {
      for (final entry in row.entries) {
        if (entry.key.toString().toLowerCase() == key.toLowerCase()) {
          final value = entry.value?.toString().trim();
          if (value != null && value.isNotEmpty) return value;
        }
      }
    }
    return null;
  }

  Future<DateTime?> _pickDate(DateTime initial) => showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );

  String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _dateTime(DateTime date) => '${_date(date)}T00:00:00';

  String _time(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}:00';

  // ---- UI helpers -----------------------------------------------------------

  InputDecoration _decoration(String label, {String? hint, IconData? icon}) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon, size: 20),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: border(_C.line),
      border: border(_C.line),
      focusedBorder: border(_C.accent, 1.6),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(
        color: _C.ink,
        fontSize: 14,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget _pickerField({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        decoration: _decoration(label, icon: icon),
        child: Text(
          value,
          style: const TextStyle(color: _C.ink, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _twoColumns(Widget a, Widget b) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(children: [a, const SizedBox(height: 12), b]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: 12),
            Expanded(child: b),
          ],
        );
      },
    );
  }

  Widget _scopeDropdown({
    required String label,
    required IconData icon,
    required int? value,
    required String allLabel,
    required List<Map<String, dynamic>> rows,
    required List<String> idKeys,
    required String fallbackName,
    required ValueChanged<int?> onChanged,
  }) {
    return DropdownButtonFormField<int?>(
      initialValue: value,
      isExpanded: true,
      borderRadius: BorderRadius.circular(12),
      decoration: _decoration(label, icon: icon),
      items: [
        DropdownMenuItem<int?>(value: null, child: Text(allLabel)),
        for (final row in rows)
          DropdownMenuItem<int?>(
            value: _id(row, idKeys),
            child: Text(
              _name(row) ?? fallbackName,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }

  Future<void> _submit() async {
    String? problem;
    if (!_toDate.isAfter(_fromDate)) {
      problem = 'To date must be after the from date.';
    } else if (_retentionDate.isBefore(_toDate)) {
      problem = 'Retention date must be on or after the to date.';
    } else if (_overlapsExistingPolicy()) {
      problem = 'This date range overlaps an existing active archive policy.';
    }
    if (problem != null) {
      setState(() => _formError = problem);
      return;
    }

    final navigator = Navigator.of(context);
    setState(() {
      _formError = null;
      _isSaving = true;
    });
    try {
      final description = _description.text.trim().isEmpty
          ? 'ANY'
          : _description.text.trim();
      final payload = <String, dynamic>{
        'policyType': _policyType,
        'description': description,
        'branchId': _branchId,
        'departmentId': _departmentId,
        'categoryId': _categoryId,
        'fromdate': _dateTime(_fromDate),
        'todate': _dateTime(_toDate),
        'retentionDate': _date(_retentionDate),
        'retentionTime': _time(_retentionTime),
        'isActive': _isActive,
      };
      if (widget.initialPolicy != null) {
        final merged = Map<String, dynamic>.from(widget.initialPolicy!);
        merged.addAll(payload);
        payload
          ..clear()
          ..addAll(merged);
      }
      await widget.onSubmit(payload);
      if (mounted) navigator.pop(true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _formError = error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initialPolicy != null;
    return AlertDialog(
      backgroundColor: _C.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isEditing ? 'Edit retention policy' : 'Add retention policy',
            style: const TextStyle(
              color: _C.ink,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Files in the date range are archived on the retention date.',
            style: TextStyle(
              color: _C.muted,
              fontSize: 14,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _section('Details'),
              DropdownButtonFormField<String>(
                key: const ValueKey('archival-policy-type'),
                initialValue: _policyType,
                isExpanded: true,
                decoration: _decoration('PolicyType *'),
                items: const [
                  DropdownMenuItem(
                    value: 'FILE_RETENTION',
                    child: Text('File Retention Policy'),
                  ),
                  DropdownMenuItem(
                    value: 'DATA_RETENTION',
                    child: Text('Data Retention Policy'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _policyType = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: _decoration(
                  'Description',
                  hint: 'Enter policy description',
                  icon: Icons.notes_outlined,
                ),
              ),
              _section('Applies to'),
              _scopeDropdown(
                label: 'Branch',
                icon: Icons.apartment_outlined,
                value: _branchId,
                allLabel: 'All branches',
                rows: widget.branches,
                idKeys: const ['id', 'branchId', 'branchID'],
                fallbackName: 'Branch',
                onChanged: (value) => setState(() => _branchId = value),
              ),
              const SizedBox(height: 12),
              _scopeDropdown(
                label: 'Department',
                icon: Icons.groups_outlined,
                value: _departmentId,
                allLabel: 'All departments',
                rows: widget.departments,
                idKeys: const ['id', 'departmentId', 'departmentID'],
                fallbackName: 'Department',
                onChanged: (value) => setState(() => _departmentId = value),
              ),
              const SizedBox(height: 12),
              _scopeDropdown(
                label: 'Category',
                icon: Icons.category_outlined,
                value: _categoryId,
                allLabel: 'All categories',
                rows: widget.categories,
                idKeys: const ['id', 'categoryId'],
                fallbackName: 'Category',
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              _section('Schedule'),
              _twoColumns(
                _pickerField(
                  label: 'From date',
                  value: _date(_fromDate),
                  icon: Icons.calendar_month_outlined,
                  onTap: () async {
                    final date = await _pickDate(_fromDate);
                    if (date != null) setState(() => _fromDate = date);
                  },
                ),
                _pickerField(
                  label: 'To date',
                  value: _date(_toDate),
                  icon: Icons.calendar_month_outlined,
                  onTap: () async {
                    final date = await _pickDate(_toDate);
                    if (date != null) setState(() => _toDate = date);
                  },
                ),
              ),
              const SizedBox(height: 12),
              _twoColumns(
                _pickerField(
                  label: 'Retention date',
                  value: _date(_retentionDate),
                  icon: Icons.event_outlined,
                  onTap: () async {
                    final date = await _pickDate(_retentionDate);
                    if (date != null) setState(() => _retentionDate = date);
                  },
                ),
                _pickerField(
                  label: 'Retention time',
                  value: _time(_retentionTime),
                  icon: Icons.schedule,
                  onTap: () async {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: _retentionTime,
                    );
                    if (time != null) setState(() => _retentionTime = time);
                  },
                ),
              ),
              const SizedBox(height: 16),
              Material(
                color: _C.bg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: _C.line),
                ),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  activeThumbColor: _C.accent,
                  title: const Text(
                    'Active',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Inactive policies are skipped'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
              ),
              if (_formError != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _C.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _C.red.withValues(alpha: 0.30)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline, color: _C.red, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _formError!,
                          style: const TextStyle(
                            color: _C.red,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _C.accent,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(isEditing ? 'Update policy' : 'Create policy'),
        ),
      ],
    );
  }
}
