import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/dms_app_bar.dart';
import '../../widgets/common/page_header.dart';

class AuditFormScreen extends StatefulWidget {
  const AuditFormScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<AuditFormScreen> createState() => _AuditFormScreenState();
}

class _AuditFormScreenState extends State<AuditFormScreen> {
  static const _allFilter = '*';

  late final ApiService _apiService;
  late final bool _ownsApiService;
  UserModel? _activeUser;
  DashboardCounts? _dashboardCounts;
  List<Map<String, dynamic>> _branches = const [];
  List<Map<String, dynamic>> _logs = const [];
  String? _employeeBranchName;
  String? _employeeDepartmentName;
  String _selectedBranch = _allFilter;
  String _selectedDepartment = _allFilter;
  String _searchQuery = '';
  int _rowsPerPage = 5;
  int _page = 0;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadAuditData();
  }

  @override
  void didUpdateWidget(covariant AuditFormScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadAuditData();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadAuditData() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final isBranchAdmin = activeUser.role == UserRole.branchAdmin;
      final isDepartmentAdmin = activeUser.role == UserRole.departmentAdmin;
      final results = await Future.wait<dynamic>([
        _apiService.getDashboardCounts(user: activeUser),
        isBranchAdmin || activeUser.role == UserRole.systemAdmin
            ? _apiService.getAllBranches(user: activeUser)
            : _apiService.getActiveRoleBranches(user: activeUser),
        _apiService.getDocumentsAuditLogs(user: activeUser),
        if (isBranchAdmin || isDepartmentAdmin)
          _apiService.getEmployeeProfile(user: activeUser),
      ]);
      final branches = results[1] as List<Map<String, dynamic>>;
      final logs = results[2] as List<Map<String, dynamic>>;
      final profile = isBranchAdmin || isDepartmentAdmin
          ? results[3] as EmployeeProfile
          : null;
      final branchId =
          profile?.branchId ??
          _findId(
            [...branches, ...logs],
            profile?.branchName,
            _branchId,
            _branchName,
          );
      final departmentId =
          profile?.departmentId ??
          _findDepartmentId(logs, branchId, profile?.departmentName);
      if (isDepartmentAdmin &&
          (profile?.branchName?.trim().isNotEmpty != true ||
              profile?.departmentName?.trim().isNotEmpty != true)) {
        throw const ApiException(
          'The employee profile must include a branch and department for audit logs.',
        );
      }
      if (isBranchAdmin && branchId == null) {
        throw const ApiException(
          'The employee branch is not available for audit log filters.',
        );
      }
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _dashboardCounts = results[0] as DashboardCounts;
        _branches = branches;
        _logs = logs;
        _employeeBranchName = profile?.branchName;
        _employeeDepartmentName = profile?.departmentName;
        _selectedBranch = isBranchAdmin || isDepartmentAdmin
            ? branchId ??
                  (isDepartmentAdmin ? profile?.branchName : null) ??
                  _allFilter
            : _allFilter;
        _selectedDepartment = isDepartmentAdmin
            ? departmentId ?? profile?.departmentName ?? _allFilter
            : _allFilter;
        _page = 0;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || user != widget.user) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  String? _findId(
    List<Map<String, dynamic>> rows,
    String? name,
    String? Function(Map<String, dynamic>) getId,
    String? Function(Map<String, dynamic>) getName,
  ) {
    final normalizedName = name?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final row in rows) {
      if (getName(row)?.trim().toLowerCase() == normalizedName) {
        return getId(row);
      }
    }
    return null;
  }

  String? _findDepartmentId(
    List<Map<String, dynamic>> logs,
    String? branchId,
    String? departmentName,
  ) {
    final normalizedName = departmentName?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final log in logs) {
      if ((branchId == null || _branchId(log) == branchId) &&
          _departmentName(log)?.trim().toLowerCase() == normalizedName) {
        return _departmentId(log);
      }
    }
    return null;
  }

  List<Map<String, dynamic>> get _branchOptions {
    final options = <String, Map<String, dynamic>>{};
    for (final branch in _branches) {
      final id = _branchId(branch);
      if (id != null) options.putIfAbsent(id, () => branch);
    }
    for (final log in _logs) {
      final id = _branchId(log);
      if (id != null) {
        options.putIfAbsent(id, () => {'id': id, 'name': _branchName(log)});
      }
    }
    final values = options.values.toList(growable: false);
    if (_activeUser?.role != UserRole.departmentAdmin) return values;
    final normalizedName = _employeeBranchName?.trim().toLowerCase();
    final scopedOptions = values
        .where(
          (branch) =>
              _branchName(branch).trim().toLowerCase() == normalizedName,
        )
        .toList(growable: false);
    if (scopedOptions.isNotEmpty || normalizedName == null) {
      return scopedOptions;
    }
    return [
      {'id': _selectedBranch, 'name': _employeeBranchName!},
    ];
  }

  List<Map<String, String>> get _departmentOptions {
    final options = _departmentOptionsFor(_selectedBranch);
    if (_activeUser?.role != UserRole.departmentAdmin) return options;
    final normalizedName = _employeeDepartmentName?.trim().toLowerCase();
    final scopedOptions = options
        .where(
          (department) =>
              department['name']?.trim().toLowerCase() == normalizedName,
        )
        .toList(growable: false);
    if (scopedOptions.isNotEmpty || normalizedName == null) {
      return scopedOptions;
    }
    return [
      {'id': _selectedDepartment, 'name': _employeeDepartmentName!},
    ];
  }

  List<Map<String, String>> _departmentOptionsFor(String branchId) {
    final options = <String, String>{};
    for (final log in _logs.where(
      (log) => branchId == _allFilter || _branchId(log) == branchId,
    )) {
      final id = _departmentId(log);
      if (id == null) continue;
      options.putIfAbsent(id, () => _departmentName(log) ?? id);
    }
    final entries = options.entries.toList()
      ..sort((first, second) => first.value.compareTo(second.value));
    return entries
        .map((entry) => {'id': entry.key, 'name': entry.value})
        .toList(growable: false);
  }

  List<Map<String, dynamic>> get _filteredLogs {
    final query = _searchQuery.trim().toLowerCase();
    return _logs
        .where((log) {
          if (!_matchesBranch(log)) return false;
          if (_activeUser?.role == UserRole.departmentAdmin &&
              _departmentName(log)?.trim().toLowerCase() !=
                  _employeeDepartmentName?.trim().toLowerCase()) {
            return false;
          }
          if (_activeUser?.role != UserRole.departmentAdmin &&
              _selectedDepartment != _allFilter &&
              _departmentId(log) != _selectedDepartment) {
            return false;
          }
          if (query.isEmpty) return true;
          final searchable =
              '${_value(log, const ['formName'])} '
                      '${_value(log, const ['activity', 'action'])} '
                      '${_value(log, const ['employeeName', 'employee'])} '
                      '${_value(log, const ['status'])} '
                      '${_value(log, const ['ipAddress'])} '
                      '${log['detailsJson'] ?? ''}'
                  .toLowerCase();
          return searchable.contains(query);
        })
        .toList(growable: false);
  }

  bool _matchesBranch(Map<String, dynamic> log) {
    if (_activeUser?.role == UserRole.departmentAdmin) {
      return _branchName(log).trim().toLowerCase() ==
          _employeeBranchName?.trim().toLowerCase();
    }
    if (_selectedBranch == _allFilter) return true;
    return _branchId(log) == _selectedBranch;
  }

  String? _branchId(Map<String, dynamic> row) {
    final nested = row['branch'];
    if (nested is Map<String, dynamic>) {
      return _value(nested, const ['id', 'branchId', 'branchID']);
    }
    return _value(row, const ['id', 'branchId', 'branchID']);
  }

  String _branchName(Map<String, dynamic> row) {
    final nested = row['branch'];
    if (nested is Map<String, dynamic>) {
      return _value(nested, const ['name', 'branchName']) ?? 'Branch';
    }
    return _value(row, const ['name', 'branchName']) ?? 'Branch';
  }

  String? _departmentId(Map<String, dynamic> row) {
    final nested = row['department'];
    if (nested is Map<String, dynamic>) {
      return _value(nested, const ['id', 'departmentId', 'departmentID']);
    }
    return _value(row, const ['departmentId', 'departmentID']);
  }

  String? _departmentName(Map<String, dynamic> row) {
    final nested = row['department'];
    if (nested is Map<String, dynamic>) {
      return _value(nested, const ['name', 'departmentName']);
    }
    return _value(row, const ['departmentName']);
  }

  String? _value(Map<String, dynamic> row, Iterable<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
      if (value is Map<String, dynamic>) {
        final nested = value['name'] ?? value['employeeName'] ?? value['id'];
        if (nested != null && nested.toString().trim().isNotEmpty) {
          return nested.toString().trim();
        }
      }
    }
    return null;
  }

  String _actionDate(Map<String, dynamic> log) {
    final value = log['createdAt'] ?? log['loginAt'];
    if (value == null) return '—';
    final milliseconds = int.tryParse(value.toString());
    final date = milliseconds == null
        ? DateTime.tryParse(value.toString())?.toLocal()
        : DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
    if (date == null) return value.toString();
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}, '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  int? get _totalDocuments {
    final counts = _dashboardCounts;
    final role = _activeUser?.role;
    if (counts == null || role == null) return null;
    final field = switch (role) {
      UserRole.systemAdmin || UserRole.branchAdmin => 'totalDocument',
      UserRole.departmentAdmin => 'totalDocumentsByDepartmentId',
      UserRole.user => 'totalDocumentsById',
    };
    return counts.count(field);
  }

  void _updateFilters(VoidCallback update) {
    setState(() {
      update();
      _page = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final logs = _filteredLogs;
    final pageCount = logs.isEmpty ? 1 : (logs.length / _rowsPerPage).ceil();
    final currentPage = _page.clamp(0, pageCount - 1);
    final firstIndex = currentPage * _rowsPerPage;
    final lastIndex = math.min(firstIndex + _rowsPerPage, logs.length);
    final visibleLogs = logs.sublist(firstIndex, lastIndex);

    return Scaffold(
      appBar: DmsAppBar(
        title: 'Audit Form',
        actions: [
          IconButton(
            tooltip: 'Refresh audit logs',
            onPressed: _isLoading ? null : _loadAuditData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (_isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _loadAuditData,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final compact = constraints.maxWidth < 700;
          final branchOptions = _branchOptions;
          return Padding(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHeader(
                  title: 'Audit activity',
                  subtitle:
                      'Review actions, forms and employee activity in one place.',
                  icon: Icons.fact_check_outlined,
                  compact: true,
                  trailing: _totalDocuments != null
                      ? CountBadge(
                          label: 'DOCUMENTS',
                          value: '${_totalDocuments!}',
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: compact
                      ? Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const ValueKey('audit-search'),
                                    decoration: const InputDecoration(
                                      hintText: 'Search audit logs',
                                      prefixIcon: Icon(Icons.search),
                                      isDense: true,
                                    ),
                                    onChanged: (value) {
                                      _updateFilters(
                                        () => _searchQuery = value,
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton.filledTonal(
                                  tooltip: 'Filter audit logs',
                                  onPressed: _showMobileFilters,
                                  icon: const Icon(Icons.tune),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _searchableFilter(
                              keyName: 'audit-mobile-branch-filter',
                              label: 'Branch',
                              value: _selectedBranch,
                              entries: [
                                if (_activeUser?.role !=
                                    UserRole.departmentAdmin)
                                  const DropdownMenuEntry(
                                    value: _allFilter,
                                    label: 'All branches',
                                  ),
                                for (final branch in branchOptions)
                                  if (_branchId(branch) case final id?)
                                    DropdownMenuEntry(
                                      value: id,
                                      label: _branchName(branch),
                                    ),
                              ],
                              enabled:
                                  _activeUser?.role != UserRole.departmentAdmin,
                              onSelected: (value) {
                                if (value == null) return;
                                _updateFilters(() {
                                  _selectedBranch = value;
                                  _selectedDepartment = _allFilter;
                                });
                              },
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: logs.isEmpty
                                  ? const Center(
                                      child: Text(
                                        'No audit records match these filters.',
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: visibleLogs.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (context, index) =>
                                          _mobileAuditRow(
                                            firstIndex + index + 1,
                                            visibleLogs[index],
                                          ),
                                    ),
                            ),
                            _buildPagination(
                              itemCount: logs.length,
                              currentPage: currentPage,
                              pageCount: pageCount,
                              firstIndex: firstIndex,
                              lastIndex: lastIndex,
                            ),
                          ],
                        )
                      : Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                _buildFilters(compact: false),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: logs.isEmpty
                                      ? const Center(
                                          child: Text(
                                            'No audit records match these filters.',
                                          ),
                                        )
                                      : SingleChildScrollView(
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: DataTable(
                                              columns: const [
                                                DataColumn(label: Text('SN')),
                                                DataColumn(
                                                  label: Text('Form Name'),
                                                ),
                                                DataColumn(
                                                  label: Text('Action Name'),
                                                ),
                                                DataColumn(
                                                  label: Text(
                                                    'Action Date & Time',
                                                  ),
                                                ),
                                                DataColumn(
                                                  label: Text('Employee'),
                                                ),
                                                DataColumn(
                                                  label: Text('Status'),
                                                ),
                                                DataColumn(
                                                  label: Text('IP Address'),
                                                ),
                                              ],
                                              rows: [
                                                for (
                                                  var index = 0;
                                                  index < visibleLogs.length;
                                                  index++
                                                )
                                                  _auditRow(
                                                    firstIndex + index + 1,
                                                    visibleLogs[index],
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                ),
                                const Divider(height: 1),
                                _buildPagination(
                                  itemCount: logs.length,
                                  currentPage: currentPage,
                                  pageCount: pageCount,
                                  firstIndex: firstIndex,
                                  lastIndex: lastIndex,
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showMobileFilters() async {
    var department = _selectedDepartment;
    var rowsPerPage = _rowsPerPage;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final departments = _departmentOptions;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Filter audit logs',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close filters',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  _searchableFilter(
                    keyName: 'audit-mobile-department',
                    label: 'Department',
                    value: department,
                    entries: [
                      if (_activeUser?.role != UserRole.departmentAdmin)
                        const DropdownMenuEntry(
                          value: _allFilter,
                          label: 'All departments',
                        ),
                      for (final option in departments)
                        if (option['id'] case final id?)
                          DropdownMenuEntry(value: id, label: option['name']!),
                    ],
                    enabled:
                        _activeUser?.role != UserRole.departmentAdmin &&
                        _selectedBranch != _allFilter,
                    onSelected: (value) {
                      if (value != null) {
                        setSheetState(() => department = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: rowsPerPage,
                    decoration: const InputDecoration(
                      labelText: 'Rows per page',
                    ),
                    items: const [5, 10, 25, 50]
                        .map(
                          (count) => DropdownMenuItem(
                            value: count,
                            child: Text('$count rows'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setSheetState(() => rowsPerPage = value);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setSheetState(() {
                          department =
                              _activeUser?.role == UserRole.departmentAdmin
                              ? _selectedDepartment
                              : _allFilter;
                          rowsPerPage = 5;
                        }),
                        child: const Text('Reset'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () {
                          _updateFilters(() {
                            if (_activeUser?.role != UserRole.departmentAdmin) {
                              _selectedDepartment = department;
                            }
                            _rowsPerPage = rowsPerPage;
                          });
                          Navigator.pop(sheetContext);
                        },
                        child: const Text('Apply filters'),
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

  Widget _buildFilters({required bool compact}) {
    final branchOptions = _branchOptions;
    final selectedBranchIsValid =
        _selectedBranch == _allFilter ||
        branchOptions.any((branch) => _branchId(branch) == _selectedBranch);
    final branchValue = selectedBranchIsValid ? _selectedBranch : _allFilter;
    final departmentOptions = _departmentOptions;
    final departmentValue =
        _selectedDepartment == _allFilter ||
            departmentOptions.any(
              (department) => department['id'] == _selectedDepartment,
            )
        ? _selectedDepartment
        : _allFilter;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fieldWidth = compact
            ? constraints.maxWidth
            : (constraints.maxWidth - 36) / 4;
        return Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            SizedBox(
              width: compact ? 88 : fieldWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Show:'),
                  DropdownButton<int>(
                    key: ValueKey(_rowsPerPage),
                    isExpanded: true,
                    value: _rowsPerPage,
                    items: const [5, 10, 25, 50]
                        .map(
                          (count) => DropdownMenuItem(
                            value: count,
                            child: Text('$count'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        _updateFilters(() {
                          _rowsPerPage = value;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
            SizedBox(
              width: compact ? constraints.maxWidth - 100 : fieldWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _searchableFilter(
                    keyName: 'audit-branch-filter',
                    label: 'Branch',
                    value: branchValue,
                    entries: [
                      if (_activeUser?.role != UserRole.departmentAdmin)
                        const DropdownMenuEntry(
                          value: _allFilter,
                          label: 'All',
                        ),
                      for (final branch in branchOptions)
                        if (_branchId(branch) case final id?)
                          DropdownMenuEntry(
                            value: id,
                            label: _branchName(branch),
                          ),
                    ],
                    enabled: _activeUser?.role != UserRole.departmentAdmin,
                    onSelected: (value) {
                      if (value == null) return;
                      _updateFilters(() {
                        _selectedBranch = value;
                        _selectedDepartment = _allFilter;
                      });
                    },
                  ),
                ],
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _searchableFilter(
                    keyName: 'audit-department-filter',
                    label: 'Department',
                    value: departmentValue,
                    entries: [
                      if (_activeUser?.role != UserRole.departmentAdmin)
                        const DropdownMenuEntry(
                          value: _allFilter,
                          label: 'All',
                        ),
                      for (final department in departmentOptions)
                        if (department['id'] case final id?)
                          DropdownMenuEntry(
                            value: id,
                            label: department['name']!,
                          ),
                    ],
                    enabled:
                        _activeUser?.role != UserRole.departmentAdmin &&
                        branchValue != _allFilter,
                    onSelected: (value) {
                      if (value == null) return;
                      _updateFilters(() {
                        _selectedDepartment = value;
                      });
                    },
                  ),
                ],
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Search'),
                  TextField(
                    key: const ValueKey('audit-search'),
                    decoration: const InputDecoration(
                      hintText: 'Search',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (value) {
                      _updateFilters(() => _searchQuery = value);
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _searchableFilter({
    required String keyName,
    required String label,
    required String value,
    required List<DropdownMenuEntry<String>> entries,
    required bool enabled,
    required ValueChanged<String?> onSelected,
  }) => KeyedSubtree(
    key: ValueKey(keyName),
    child: LayoutBuilder(
      builder: (context, constraints) => DropdownMenu<String>(
        key: ValueKey('$keyName-$value'),
        width: constraints.maxWidth,
        initialSelection: value,
        enabled: enabled,
        enableFilter: true,
        enableSearch: true,
        requestFocusOnTap: true,
        label: Text(label),
        inputDecorationTheme: const InputDecorationTheme(
          isDense: true,
          border: OutlineInputBorder(),
        ),
        dropdownMenuEntries: entries,
        onSelected: onSelected,
      ),
    ),
  );

  Widget _mobileAuditRow(int serialNumber, Map<String, dynamic> log) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$serialNumber',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _value(log, const ['formName']) ?? '—',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _value(log, const ['activity', 'action']) ?? '—',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _statusChip(_value(log, const ['status']) ?? '—'),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _auditDetail(
                Icons.person_outline,
                'Employee',
                _value(log, const ['employeeName']) ?? '—',
              ),
              _auditDetail(Icons.schedule, 'Date', _actionDate(log)),
              _auditDetail(
                Icons.wifi,
                'IP',
                _value(log, const ['ipAddress']) ?? '—',
              ),
              _auditDetail(
                Icons.business_outlined,
                'Branch',
                _branchDisplayName(log),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _auditDetail(IconData icon, String label, String value) =>
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '$label: $value',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );

  String _branchDisplayName(Map<String, dynamic> log) {
    final id = _branchId(log);
    if (id == null) return '—';
    for (final branch in _branchOptions) {
      if (_branchId(branch) == id) return _branchName(branch);
    }
    return id;
  }

  Color _statusColor(String status) => switch (status.toLowerCase()) {
    'success' => Colors.green,
    'pending' => Colors.orange,
    'failed' || 'failure' || 'error' => Colors.red,
    _ => Theme.of(context).colorScheme.primary,
  };

  Widget _statusChip(String status) {
    final color = _statusColor(status);
    return Chip(
      label: Text(status),
      backgroundColor: color.withValues(alpha: .12),
      labelStyle: TextStyle(color: color),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }

  DataRow _auditRow(int serialNumber, Map<String, dynamic> log) {
    final status = _value(log, const ['status']) ?? '—';
    return DataRow(
      cells: [
        DataCell(Text('$serialNumber')),
        DataCell(Text(_value(log, const ['formName']) ?? '—')),
        DataCell(Text(_value(log, const ['activity', 'action']) ?? '—')),
        DataCell(Text(_actionDate(log))),
        DataCell(Text(_value(log, const ['employeeName']) ?? '—')),
        DataCell(_statusChip(status)),
        DataCell(Text(_value(log, const ['ipAddress']) ?? '—')),
      ],
    );
  }

  Widget _buildPagination({
    required int itemCount,
    required int currentPage,
    required int pageCount,
    required int firstIndex,
    required int lastIndex,
  }) {
    final firstItem = itemCount == 0 ? 0 : firstIndex + 1;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing $firstItem-$lastIndex of $itemCount',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: currentPage == 0
                ? null
                : () => setState(() => _page = currentPage - 1),
            icon: const Icon(Icons.chevron_left),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
          ),
          Text('${currentPage + 1} / $pageCount'),
          IconButton(
            tooltip: 'Next page',
            onPressed: currentPage + 1 >= pageCount
                ? null
                : () => setState(() => _page = currentPage + 1),
            icon: const Icon(Icons.chevron_right),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}
