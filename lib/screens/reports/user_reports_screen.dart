import 'package:flutter/material.dart';

import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../../services/attachment_opener.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/dms_app_bar.dart';
import '../../widgets/common/page_header.dart';

class UserReportsScreen extends StatefulWidget {
  const UserReportsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<UserReportsScreen> createState() => _UserReportsScreenState();
}

class _UserReportsScreenState extends State<UserReportsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;

  UserModel? _activeUser;
  EmployeeProfile? _employeeProfile;
  List<Map<String, dynamic>> _branches = const [];
  List<Map<String, dynamic>> _departments = const [];
  String? _branchId;
  String? _departmentId;
  String _selectedStatus = '';
  DateTime? _startDate;
  DateTime? _endDate;
  String? _error;
  String? _actionError;
  String? _generatingFormat;
  bool _isLoading = true;
  bool _isLoadingDepartments = false;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant UserReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadData();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadData() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
      _actionError = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final results = await Future.wait<dynamic>([
        _apiService.getAllBranches(user: activeUser),
        _apiService.getEmployeeProfile(user: activeUser),
      ]);
      final branches = results[0] as List<Map<String, dynamic>>;
      final employeeProfile = results[1] as EmployeeProfile;
      final branchId =
          employeeProfile.branchId ??
          _optionId(
            branches,
            employeeProfile.branchName,
            const ['id', 'branchId', 'branchID', 'branchMasterId'],
            const ['branchName', 'branchMasterName', 'name', 'branch'],
          );
      final isDepartmentAdmin = activeUser.role == UserRole.departmentAdmin;
      if (isDepartmentAdmin &&
          (branchId == null ||
              employeeProfile.branchName?.trim().isNotEmpty != true ||
              (employeeProfile.departmentId == null &&
                  employeeProfile.departmentName?.trim().isNotEmpty != true))) {
        throw const ApiException(
          'The employee profile must include a branch and department for user reports.',
        );
      }
      final branchOptions = [...branches];
      if (isDepartmentAdmin &&
          !branchOptions.any(
            (branch) =>
                _value(branch, const [
                  'id',
                  'branchId',
                  'branchID',
                  'branchMasterId',
                  'branchMasterID',
                ]) ==
                branchId,
          )) {
        branchOptions.add({
          'id': branchId,
          'branchName': employeeProfile.branchName,
        });
      }
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _branches = branchOptions;
        _employeeProfile = employeeProfile;
        _departments = const [];
        _branchId = activeUser.role == UserRole.branchAdmin || isDepartmentAdmin
            ? branchId
            : null;
        _departmentId = null;
        _selectedStatus = '';
        _startDate = null;
        _endDate = null;
        _isLoading = false;
      });
      if (branchId != null &&
          (activeUser.role == UserRole.branchAdmin || isDepartmentAdmin)) {
        await _selectBranch(branchId);
        if (isDepartmentAdmin && mounted && user == widget.user) {
          final departmentId =
              employeeProfile.departmentId ??
              _optionId(
                _departments,
                employeeProfile.departmentName,
                const [
                  'id',
                  'departmentId',
                  'departmentID',
                  'departmentMasterId',
                ],
                const ['departmentName', 'departmentMasterName', 'name'],
              );
          if (departmentId == null) {
            setState(() {
              _error =
                  'The employee department is not available in the branch department list.';
            });
            return;
          }
          setState(() {
            _departmentId = departmentId;
            if (!_departments.any(
              (department) =>
                  _value(department, const [
                    'id',
                    'departmentId',
                    'departmentID',
                    'departmentMasterId',
                    'departmentMasterID',
                  ]) ==
                  departmentId,
            )) {
              _departments = [
                ..._departments,
                {
                  'id': departmentId,
                  'departmentName':
                      employeeProfile.departmentName ?? departmentId,
                },
              ];
            }
          });
        }
      }
    } on ApiException catch (error) {
      if (!mounted || user != widget.user) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  String? _optionId(
    List<Map<String, dynamic>> rows,
    String? name,
    List<String> idKeys,
    List<String> nameKeys,
  ) {
    final normalizedName = name?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final row in rows) {
      if (_value(row, nameKeys)?.toLowerCase() == normalizedName) {
        return _value(row, idKeys);
      }
    }
    return null;
  }

  Future<void> _selectBranch(String? branchId) async {
    setState(() {
      _branchId = branchId;
      _departmentId = null;
      _departments = const [];
      _isLoadingDepartments = branchId != null;
      _actionError = null;
    });
    if (branchId == null) return;

    try {
      final user = _activeUser;
      if (user == null) {
        throw const ApiException('The active account role is not available.');
      }
      final departments = await _apiService.getDepartmentsByBranch(
        user: user,
        branchId: branchId,
      );
      if (!mounted || branchId != _branchId) return;
      setState(() {
        _departments = departments;
        _isLoadingDepartments = false;
      });
    } on ApiException catch (error) {
      if (!mounted || branchId != _branchId) return;
      setState(() {
        _actionError = error.message;
        _isLoadingDepartments = false;
      });
    }
  }

  Future<void> _generateReport(String docType) async {
    if (_branchId == null || _departmentId == null) {
      setState(() => _actionError = 'Select a branch and department.');
      return;
    }
    if (_startDate == null || _endDate == null) {
      setState(() => _actionError = 'Select a start date and end date.');
      return;
    }
    if (_startDate!.isAfter(_endDate!)) {
      setState(
        () => _actionError = 'Start Date must be on or before End Date.',
      );
      return;
    }

    setState(() {
      _generatingFormat = docType;
      _actionError = null;
    });
    try {
      final user = _activeUser;
      if (user == null) {
        throw const ApiException('The active account role is not available.');
      }
      final report = await _apiService.generateEmployeeReport(
        user: user,
        branchId: _branchId!,
        departmentId: _departmentId!,
        status: _selectedStatus,
        startDate: _requestDate(_startDate!, isEnd: false),
        endDate: _requestDate(_endDate!, isEnd: true),
        docType: docType,
      );
      final result = await openAttachmentFile(
        name: report.fileName,
        bytes: report.bytes,
        mimeType: report.mimeType,
      );
      if (!mounted) return;
      final message = result == AttachmentOpenResult.downloaded
          ? '$docType report downloaded.'
          : '$docType report opened.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _actionError = error.message);
    } on AttachmentOpenException catch (error) {
      if (!mounted) return;
      setState(() => _actionError = error.message);
    } finally {
      if (mounted) setState(() => _generatingFormat = null);
    }
  }

  String _requestDate(DateTime date, {required bool isEnd}) {
    final localDate = isEnd
        ? DateTime(date.year, date.month, date.day, 23, 59, 59, 999)
        : DateTime(date.year, date.month, date.day);
    return localDate.toUtc().toIso8601String();
  }

  String? _value(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
      if (value is Map<String, dynamic>) {
        final nested = _value(value, const ['id', 'name']);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  Widget _dropdown({
    required String label,
    required String fieldKey,
    required String? selectedId,
    required List<Map<String, dynamic>> rows,
    required List<String> idKeys,
    required List<String> nameKeys,
    required ValueChanged<String?>? onChanged,
    bool locked = false,
  }) {
    final options = <String, String>{};
    for (final row in rows) {
      final id = _value(row, idKeys);
      if (id != null) {
        options.putIfAbsent(id, () => _value(row, nameKeys) ?? id);
      }
    }
    return DropdownButtonFormField<String?>(
      key: ValueKey(fieldKey),
      initialValue: selectedId,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        enabled: !locked,
        filled: locked,
        fillColor: locked ? const Color(0xFFE5E7EB) : null,
      ),
      items: [
        if (!locked)
          const DropdownMenuItem<String?>(value: null, child: Text('Select')),
        ...options.entries
            .where((entry) => !locked || entry.key == selectedId)
            .map(
              (entry) => DropdownMenuItem<String?>(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
            ),
      ],
      onChanged: locked ? null : onChanged,
    );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final selectedDate = isStart ? _startDate : _endDate;
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = date;
      } else {
        _endDate = date;
      }
      _actionError = null;
    });
  }

  String _displayDate(DateTime? date) {
    if (date == null) return '';
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  Widget _dateField({
    required String label,
    required bool isStart,
    required double width,
  }) {
    final date = isStart ? _startDate : _endDate;
    return SizedBox(
      width: width,
      child: TextFormField(
        key: ValueKey('$label-${_displayDate(date)}'),
        initialValue: _displayDate(date),
        readOnly: true,
        onTap: () => _pickDate(isStart: isStart),
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
      ),
    );
  }

  Widget _filters() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Report filters',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 520
                  ? 2
                  : 1;
              final fieldWidth =
                  (constraints.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: fieldWidth,
                    child: _dropdown(
                      label: 'Branch',
                      fieldKey: 'user-report-branch',
                      selectedId: _branchId,
                      rows: _branches,
                      idKeys: const [
                        'id',
                        'branchId',
                        'branchID',
                        'branchMasterId',
                        'branchMasterID',
                      ],
                      nameKeys: const [
                        'branchName',
                        'branchMasterName',
                        'name',
                        'branch',
                      ],
                      onChanged: _selectBranch,
                      locked:
                          _activeUser?.role == UserRole.departmentAdmin ||
                          _activeUser?.role == UserRole.branchAdmin,
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: _dropdown(
                      label: _isLoadingDepartments
                          ? 'Loading departments...'
                          : 'Department',
                      fieldKey: 'user-report-department-$_branchId',
                      selectedId: _departmentId,
                      rows: _departments,
                      idKeys: const [
                        'id',
                        'departmentId',
                        'departmentID',
                        'departmentMasterId',
                        'departmentMasterID',
                      ],
                      nameKeys: const [
                        'departmentName',
                        'departmentMasterName',
                        'name',
                        'department',
                      ],
                      onChanged: _branchId == null || _isLoadingDepartments
                          ? null
                          : (value) => setState(() {
                              _departmentId = value;
                              _actionError = null;
                            }),
                      locked: _activeUser?.role == UserRole.departmentAdmin,
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('user-report-status'),
                      initialValue: _selectedStatus,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(value: '', child: Text('All')),
                        DropdownMenuItem(
                          value: 'Active',
                          child: Text('Active'),
                        ),
                        DropdownMenuItem(
                          value: 'Inactive',
                          child: Text('Inactive'),
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        _selectedStatus = value ?? '';
                        _actionError = null;
                      }),
                    ),
                  ),
                  _dateField(
                    label: 'Start Date',
                    isStart: true,
                    width: fieldWidth,
                  ),
                  _dateField(
                    label: 'End Date',
                    isStart: false,
                    width: fieldWidth,
                  ),
                ],
              );
            },
          ),
          if (_actionError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _actionError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _generatingFormat == null && !_isLoadingDepartments
                    ? () => _generateReport('PDF')
                    : null,
                icon: _generatingFormat == 'PDF'
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF'),
              ),
              OutlinedButton.icon(
                onPressed: _generatingFormat == null && !_isLoadingDepartments
                    ? () => _generateReport('Excel')
                    : null,
                icon: _generatingFormat == 'Excel'
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.table_chart_outlined),
                label: const Text('Excel'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'User Reports',
      actions: [
        IconButton(
          tooltip: 'Refresh user report data',
          onPressed: _isLoading ? null : _loadData,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _loadData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const PageHeader(
                title: 'User reports',
                subtitle:
                    'Create export-ready reports using your permitted organisation scope.',
                icon: Icons.people_alt_outlined,
                compact: true,
              ),
              const SizedBox(height: 14),
              _employeeDetails(),
              _filters(),
            ],
          ),
  );

  Widget _employeeDetails() {
    final profile = _employeeProfile;
    if (profile == null) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Employee details',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(profile.name),
            Text(profile.email),
            if (profile.branchName?.isNotEmpty == true)
              Text('Branch: ${profile.branchName}'),
            if (profile.departmentName?.isNotEmpty == true)
              Text('Department: ${profile.departmentName}'),
          ],
        ),
      ),
    );
  }
}
