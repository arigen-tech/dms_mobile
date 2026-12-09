import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../services/attachment_opener.dart';
import '../../widgets/common/dms_app_bar.dart';
import '../../widgets/report_action_buttons.dart';

class DownloadReportsScreen extends StatefulWidget {
  const DownloadReportsScreen({
    super.key,
    required this.user,
    this.apiService,
    this.title = 'Download Reports',
    this.actionType = 'DOWNLOAD',
    this.actionTypes,
    this.sendAllActionTypesWhenUnselected = true,
    this.useActiveRoleBranches = false,
    this.useActiveCategories = false,
    this.fileReportActionType,
    this.searchOnLoad = true,
    this.loadReportContext = false,
    this.lockBranchFilter = false,
    this.lockDepartmentFilter = false,
  });

  final UserModel user;
  final ApiService? apiService;
  final String title;
  final String actionType;
  final List<String>? actionTypes;
  final bool sendAllActionTypesWhenUnselected;
  final bool useActiveRoleBranches;
  final bool useActiveCategories;
  final String? fileReportActionType;
  final bool searchOnLoad;
  final bool loadReportContext;
  final bool lockBranchFilter;
  final bool lockDepartmentFilter;

  @override
  State<DownloadReportsScreen> createState() => _DownloadReportsScreenState();
}

class _DownloadReportsScreenState extends State<DownloadReportsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;

  List<Map<String, dynamic>> _branches = const [];
  List<Map<String, dynamic>> _departments = const [];
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _reports = const [];
  String? _branchId;
  String? _departmentId;
  String? _categoryId;
  String? _selectedActionType;
  DateTime? _fromDate;
  DateTime? _toDate;
  String? _error;
  String? _searchError;
  UserModel? _activeUser;
  int? _selectedReportIndex;
  bool _isLoading = true;
  bool _isLoadingDepartments = false;
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadFiltersAndReports();
  }

  @override
  void didUpdateWidget(covariant DownloadReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadFiltersAndReports();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadFiltersAndReports() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
      _searchError = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final isScopedAdmin =
          activeUser.role == UserRole.branchAdmin ||
          activeUser.role == UserRole.departmentAdmin ||
          (widget.lockBranchFilter &&
              activeUser.role == UserRole.user &&
              widget.lockDepartmentFilter);
      final isDepartmentAdmin = activeUser.role == UserRole.departmentAdmin;
      final isLockedUser =
          activeUser.role == UserRole.user &&
          widget.lockBranchFilter &&
          widget.lockDepartmentFilter;
      final options = await Future.wait<dynamic>([
        widget.useActiveRoleBranches
            ? _apiService.getActiveRoleBranches(user: activeUser)
            : _apiService.getAllBranches(user: activeUser),
        widget.useActiveCategories
            ? _apiService.getActiveCategories(user: activeUser)
            : _apiService.getAllCategories(user: activeUser),
        if (widget.loadReportContext) ...[
          _apiService.getDashboardCounts(user: activeUser),
          _apiService.getEmployeeProfile(user: activeUser),
        ],
        if (isScopedAdmin && !widget.loadReportContext)
          _apiService.getEmployeeProfile(user: activeUser),
      ]);
      final branches = options[0] as List<Map<String, dynamic>>;
      final categories = options[1] as List<Map<String, dynamic>>;
      final employeeProfile = widget.loadReportContext
          ? options[3] as EmployeeProfile
          : isScopedAdmin
          ? options[2] as EmployeeProfile
          : null;
      final branchId =
          employeeProfile?.branchId ??
          _optionId(
            branches,
            employeeProfile?.branchName,
            const ['id', 'branchId', 'branchID', 'branchMasterId'],
            const ['branchName', 'branchMasterName', 'name', 'branch'],
          );
      if ((isDepartmentAdmin || isLockedUser) &&
          (branchId == null ||
              employeeProfile?.branchName?.trim().isNotEmpty != true ||
              (employeeProfile?.departmentId == null &&
                  employeeProfile?.departmentName?.trim().isNotEmpty !=
                      true))) {
        throw const ApiException(
          'The employee profile must include a branch and department for reports.',
        );
      }
      final branchOptions = [...branches];
      if ((isDepartmentAdmin || isLockedUser) &&
          !branchOptions.any(
            (branch) =>
                _value(branch, const [
                  'id',
                  'branchId',
                  'branchID',
                  'branchMasterId',
                ]) ==
                branchId,
          )) {
        branchOptions.add({
          'id': branchId,
          'branchName': employeeProfile!.branchName,
        });
      }
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _branches = branchOptions;
        _departments = const [];
        _categories = categories;
        _branchId = isScopedAdmin ? branchId : null;
        _departmentId = isDepartmentAdmin || isLockedUser
            ? employeeProfile?.departmentId
            : null;
        _categoryId = null;
        _selectedActionType = null;
        _fromDate = null;
        _toDate = null;
        _isLoading = false;
      });
      if (isScopedAdmin && branchId != null) {
        await _selectBranch(branchId);
        if ((isDepartmentAdmin || isLockedUser) &&
            mounted &&
            user == widget.user) {
          final departmentId =
              employeeProfile?.departmentId ??
              _optionId(
                _departments,
                employeeProfile?.departmentName,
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
                  ]) ==
                  departmentId,
            )) {
              _departments = [
                ..._departments,
                {
                  'id': departmentId,
                  'departmentName':
                      employeeProfile?.departmentName ?? departmentId,
                },
              ];
            }
          });
        }
      }
      if (widget.searchOnLoad) await _searchReports(activeUser);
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
      _searchError = null;
    });
    if (branchId == null) return;

    try {
      final activeUser = _activeUser;
      if (activeUser == null) {
        throw const ApiException('The active account role is not available.');
      }
      final departments = await _apiService.getDepartmentsByBranch(
        user: activeUser,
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
        _searchError = error.message;
        _isLoadingDepartments = false;
      });
    }
  }

  Future<void> _searchReports([UserModel? activeUser]) async {
    if (_fromDate != null && _toDate != null && _fromDate!.isAfter(_toDate!)) {
      setState(() => _searchError = 'From Date must be on or before To Date.');
      return;
    }

    setState(() {
      _isSearching = true;
      _searchError = null;
    });
    try {
      final user = activeUser ?? _activeUser;
      if (user == null) {
        throw const ApiException('The active account role is not available.');
      }
      final actionTypes = widget.actionTypes;
      final reports = await _apiService.searchUploadReports(
        user: user,
        branchId: _branchId,
        departmentId: _departmentId,
        categoryId: _categoryId,
        empId: user.role == UserRole.systemAdmin ? null : user.id.toString(),
        fromDate: _dateTimeForRequest(_fromDate, isEnd: false),
        toDate: _dateTimeForRequest(_toDate, isEnd: true),
        actionTypes: actionTypes == null
            ? [widget.actionType]
            : _selectedActionType == null
            ? widget.sendAllActionTypesWhenUnselected
                  ? actionTypes
                  : null
            : [_selectedActionType!],
      );
      if (!mounted || user != _activeUser) return;
      setState(() {
        _reports = reports;
        _selectedReportIndex = null;
        _isSearching = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _searchError = error.message;
        _isSearching = false;
      });
    }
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
    required String keyName,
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
      key: ValueKey(keyName),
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
          const DropdownMenuItem<String?>(value: null, child: Text('All')),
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

  Future<void> _pickDate({required bool fromDate}) async {
    final selectedDate = fromDate ? _fromDate : _toDate;
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setState(() {
      if (fromDate) {
        _fromDate = date;
      } else {
        _toDate = date;
      }
    });
  }

  String? _dateForRequest(DateTime? date) {
    if (date == null) return null;
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String? _dateTimeForRequest(DateTime? date, {required bool isEnd}) {
    if (date == null) return null;
    final localDate = isEnd
        ? DateTime(date.year, date.month, date.day, 23, 59, 59, 999)
        : DateTime(date.year, date.month, date.day);
    return localDate.toUtc().toIso8601String();
  }

  String _reportDate(dynamic value) {
    DateTime? date;
    if (value is List && value.length >= 3) {
      final parts = value.map((part) => int.tryParse('$part')).toList();
      if (parts.take(3).every((part) => part != null)) {
        date = DateTime(
          parts[0]!,
          parts[1]!,
          parts[2]!,
          parts.length > 3 ? parts[3] ?? 0 : 0,
          parts.length > 4 ? parts[4] ?? 0 : 0,
          parts.length > 5 ? parts[5] ?? 0 : 0,
        );
      }
    } else if (value != null) {
      date = DateTime.tryParse(value.toString());
    }
    if (date == null) return value?.toString() ?? '—';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String _actionTypeLabel([String? actionType]) {
    final type =
        actionType ??
        (widget.actionTypes == null ? widget.actionType : _selectedActionType);
    if (type == null) return 'All Actions';
    if (type.toUpperCase() == 'REJECT' || type.toUpperCase() == 'REJECTED') {
      return 'Rejected';
    }
    return type
        .toLowerCase()
        .split('_')
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }

  bool _isReportAction(Map<String, dynamic> report) {
    final configuredActionType = widget.fileReportActionType?.toUpperCase();
    if (configuredActionType == null) return false;
    final reportActionType = _value(report, const [
      'actionType',
    ])?.toUpperCase();
    return reportActionType == configuredActionType ||
        (widget.actionTypes == null &&
            widget.actionType.toUpperCase() == configuredActionType);
  }

  bool get _useReportFileActions {
    final reportActionType = widget.fileReportActionType?.toUpperCase();
    final selectedActionType = widget.actionTypes == null
        ? widget.actionType
        : _selectedActionType;
    return reportActionType != null &&
        selectedActionType?.toUpperCase() == reportActionType;
  }

  Future<EmployeeReportFile> _actionReportFile(String flag) {
    final user = _activeUser;
    if (user == null) {
      throw const ApiException('The active account role is not available.');
    }
    final actionType = widget.fileReportActionType?.toUpperCase();
    return switch (actionType) {
      'UPLOAD' => _apiService.exportUploadedDocuments(
        user: user,
        docType: flag.toUpperCase() == 'E' ? 'EXCEL' : 'PDF',
        branchId: _branchId,
        departmentId: _departmentId,
        startDate: _dateTimeForRequest(_fromDate, isEnd: false),
        endDate: _dateTimeForRequest(_toDate, isEnd: true),
      ),
      'ARCHIVE' => _apiService.generateArchivedFilesReport(
        user: user,
        branchId: _branchId,
        departmentId: _departmentId,
        categoryId: _categoryId,
        flag: flag,
      ),
      _ => throw const ApiException('Unsupported report file action.'),
    };
  }

  Future<void> _viewSelectedReport() async {
    final index = _selectedReportIndex;
    if (index == null || index >= _reports.length) return;
    final report = _reports[index];
    if (widget.fileReportActionType != null && _isReportAction(report)) {
      final file = await _actionReportFile('D');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Scaffold(
          appBar: DmsAppBar(
            title: file.fileName,
            leading: IconButton(
              tooltip: 'Close preview',
              onPressed: () => Navigator.pop(dialogContext),
              icon: const Icon(Icons.close),
            ),
          ),
          body: PdfPreview(
            build: (_) async => file.bytes,
            allowPrinting: false,
            allowSharing: false,
            canChangeOrientation: false,
            canChangePageFormat: false,
          ),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_value(report, const ['documentName']) ?? 'Report'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Title: ${_value(report, const ['title']) ?? '—'}'),
            Text('Category: ${_value(report, const ['category']) ?? '—'}'),
            Text('Version: ${_value(report, const ['version']) ?? '—'}'),
            Text(
              'Action type: ${_actionTypeLabel(_value(report, const ['actionType']))}',
            ),
            Text('Action date: ${_reportDate(report['actionDate'])}'),
            Text('Action by: ${_value(report, const ['actionBy']) ?? '—'}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _printActionReport() async {
    final file = await _actionReportFile('P');
    if (widget.fileReportActionType?.toUpperCase() == 'UPLOAD') {
      final result = await openAttachmentFile(
        name: file.fileName,
        bytes: file.bytes,
        mimeType: file.mimeType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == AttachmentOpenResult.downloaded
                ? 'PDF report downloaded.'
                : 'PDF report opened.',
          ),
        ),
      );
      return;
    }
    await Printing.layoutPdf(onLayout: (_) async => file.bytes);
  }

  Future<void> _exportActionReportExcel() async {
    final file = await _actionReportFile('E');
    final result = await openAttachmentFile(
      name: file.fileName,
      bytes: file.bytes,
      mimeType: file.mimeType,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result == AttachmentOpenResult.downloaded
              ? 'Excel report downloaded.'
              : 'Excel report opened.',
        ),
      ),
    );
  }

  Widget _dateField({required String label, required bool fromDate}) =>
      SizedBox(
        width: 190,
        child: TextFormField(
          key: ValueKey(
            '$label-${_dateForRequest(fromDate ? _fromDate : _toDate)}',
          ),
          initialValue: _dateForRequest(fromDate ? _fromDate : _toDate) ?? '',
          readOnly: true,
          onTap: () => _pickDate(fromDate: fromDate),
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
          ),
        ),
      );

  Widget _actionTypeFilter() {
    final actionTypes = widget.actionTypes;
    if (actionTypes == null) {
      return SizedBox(
        width: 170,
        child: TextFormField(
          initialValue: _actionTypeLabel(),
          readOnly: true,
          decoration: const InputDecoration(labelText: 'Action Type'),
        ),
      );
    }

    return SizedBox(
      width: 190,
      child: DropdownButtonFormField<String?>(
        key: const ValueKey('report-action-type-filter'),
        initialValue: _selectedActionType,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Action Type'),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('All Actions'),
          ),
          ...actionTypes.map(
            (actionType) => DropdownMenuItem<String?>(
              value: actionType,
              child: Text(_actionTypeLabel(actionType)),
            ),
          ),
        ],
        onChanged: (value) => setState(() {
          _selectedActionType = value;
          _searchError = null;
        }),
      ),
    );
  }

  Widget _filterForm() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 190,
                child: _dropdown(
                  label: 'Branch',
                  keyName: 'report-branch-filter',
                  selectedId: _branchId,
                  rows: _branches,
                  idKeys: const ['id', 'branchId', 'branchID'],
                  nameKeys: const ['branchName', 'name', 'branch'],
                  onChanged: _selectBranch,
                  locked:
                      _activeUser?.role == UserRole.departmentAdmin ||
                      (widget.lockBranchFilter &&
                          (_activeUser?.role == UserRole.branchAdmin ||
                              (_activeUser?.role == UserRole.user &&
                                  widget.lockDepartmentFilter))),
                ),
              ),
              SizedBox(
                width: 190,
                child: _dropdown(
                  label: 'Department',
                  keyName: 'report-department-filter',
                  selectedId: _departmentId,
                  rows: _departments,
                  idKeys: const ['id', 'departmentId', 'departmentID'],
                  nameKeys: const ['departmentName', 'name', 'department'],
                  onChanged: _branchId == null
                      ? null
                      : (value) => setState(() => _departmentId = value),
                  locked:
                      _activeUser?.role == UserRole.departmentAdmin ||
                      (widget.lockDepartmentFilter &&
                          _activeUser?.role == UserRole.user),
                ),
              ),
              SizedBox(
                width: 190,
                child: _dropdown(
                  label: 'Category',
                  keyName: 'report-category-filter',
                  selectedId: _categoryId,
                  rows: _categories,
                  idKeys: const ['id', 'categoryId', 'categoryID'],
                  nameKeys: const ['categoryName', 'name', 'category'],
                  onChanged: (value) => setState(() => _categoryId = value),
                ),
              ),
              _actionTypeFilter(),
              _dateField(label: 'From Date', fromDate: true),
              _dateField(label: 'To Date', fromDate: false),
            ],
          ),
          if (_searchError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _searchError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _isSearching || _isLoadingDepartments
                ? null
                : _searchReports,
            child: const Text('Search'),
          ),
        ],
      ),
    ),
  );

  Widget _reportActions() {
    final index = _selectedReportIndex;
    final selectedReport = index == null || index >= _reports.length
        ? null
        : _reports[index];
    return ReportActionButtons(
      reports: _reports,
      fileName: widget.title,
      selectedReport: selectedReport,
      onView: selectedReport == null ? null : _viewSelectedReport,
      onPrint: _useReportFileActions ? _printActionReport : null,
      onExportExcel: _useReportFileActions ? _exportActionReportExcel : null,
      pdfActionLabel:
          _useReportFileActions &&
              widget.fileReportActionType?.toUpperCase() == 'UPLOAD'
          ? 'Download PDF'
          : 'Print',
    );
  }

  Widget _reportResults() {
    if (_isSearching) return const Center(child: CircularProgressIndicator());
    if (_reports.isEmpty) {
      return const Center(child: Text('No reports match these filters.'));
    }
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 700
          ? ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: _reports.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, index) => _reportCard(index),
            )
          : SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Document')),
                    DataColumn(label: Text('Title')),
                    DataColumn(label: Text('Category')),
                    DataColumn(label: Text('Version')),
                    DataColumn(label: Text('Action Type')),
                    DataColumn(label: Text('Action Date')),
                    DataColumn(label: Text('Action By')),
                  ],
                  rows: [
                    for (var index = 0; index < _reports.length; index++)
                      DataRow(
                        selected: _selectedReportIndex == index,
                        onSelectChanged: (selected) => setState(
                          () => _selectedReportIndex = selected == true
                              ? index
                              : null,
                        ),
                        cells: [
                          DataCell(
                            Text(
                              _value(_reports[index], const ['documentName']) ??
                                  '—',
                            ),
                          ),
                          DataCell(
                            Text(
                              _value(_reports[index], const ['title']) ?? '—',
                            ),
                          ),
                          DataCell(
                            Text(
                              _value(_reports[index], const ['category']) ??
                                  '—',
                            ),
                          ),
                          DataCell(
                            Text(
                              _value(_reports[index], const ['version']) ?? '—',
                            ),
                          ),
                          DataCell(
                            Text(
                              _actionTypeLabel(
                                _value(_reports[index], const ['actionType']),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(_reportDate(_reports[index]['actionDate'])),
                          ),
                          DataCell(
                            Text(
                              _value(_reports[index], const ['actionBy']) ??
                                  '—',
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _reportCard(int index) {
    final report = _reports[index];
    final selected = _selectedReportIndex == index;
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: selected ? theme.colorScheme.primaryContainer : null,
      child: InkWell(
        onTap: () =>
            setState(() => _selectedReportIndex = selected ? null : index),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Checkbox(
                    value: selected,
                    onChanged: (value) => setState(
                      () => _selectedReportIndex = value == true ? index : null,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _value(report, const ['documentName']) ?? '—',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(_value(report, const ['title']) ?? '—'),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  _reportField(
                    'Category',
                    _value(report, const ['category']) ?? '—',
                  ),
                  _reportField(
                    'Version',
                    _value(report, const ['version']) ?? '—',
                  ),
                  _reportField(
                    'Action type',
                    _actionTypeLabel(_value(report, const ['actionType'])),
                  ),
                  _reportField(
                    'Action date',
                    _reportDate(report['actionDate']),
                  ),
                  _reportField(
                    'Action by',
                    _value(report, const ['actionBy']) ?? '—',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportField(String label, String value) => SizedBox(
    width: 140,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: widget.title,
      actions: [
        IconButton(
          tooltip: 'Refresh reports',
          onPressed: _isLoading || _isSearching ? null : _loadFiltersAndReports,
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
                    onPressed: _loadFiltersAndReports,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.actionType == 'TRASH') ...[
                    Text(
                      'Trash Reports',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _filterForm(),
                  const SizedBox(height: 12),
                  _reportActions(),
                  const SizedBox(height: 12),
                  Text('${_reports.length} reports'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: math.max(220, constraints.maxHeight * .55),
                    child: Card(child: _reportResults()),
                  ),
                ],
              ),
            ),
          ),
  );
}
