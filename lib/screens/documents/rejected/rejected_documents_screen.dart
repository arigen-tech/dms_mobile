import 'package:flutter/material.dart';

import '../../../models/dashboard_model.dart';
import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../document_browser.dart';
import 'rejected_document_detail_screen.dart';

class RejectedDocumentsScreen extends StatefulWidget {
  const RejectedDocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
  });

  final UserModel user;
  final ApiService? apiService;

  @override
  State<RejectedDocumentsScreen> createState() =>
      _RejectedDocumentsScreenState();
}

class _RejectedDocumentsScreenState extends State<RejectedDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  List<DocumentModel> _documents = const [];
  List<String> _departments = const [];
  List<String> _branches = const [];
  List<Map<String, dynamic>> _branchRows = const [];
  String? _branchName;
  String? _employeeDepartmentName;
  String _selectedBranchName = '*';
  UserModel? _activeUser;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadRejectedData();
  }

  @override
  void didUpdateWidget(covariant RejectedDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadRejectedData();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadRejectedData() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final isUserRole = user.role == UserRole.user;
      final isBranchAdmin = user.role == UserRole.branchAdmin;
      final isDepartmentAdmin = user.role == UserRole.departmentAdmin;
      final isSystemAdmin = user.role == UserRole.systemAdmin;
      final activeUser = await _apiService.getActiveRole(user: user);
      final results = await Future.wait<dynamic>([
        if (isUserRole) _apiService.getDashboardCounts(user: activeUser),
        isUserRole
            ? _apiService.getActiveRoleBranches(user: activeUser)
            : _apiService.getAllBranches(user: activeUser),
        if (isUserRole || isBranchAdmin || isDepartmentAdmin)
          _apiService.getEmployeeProfile(user: activeUser),
        if (!isSystemAdmin && !isBranchAdmin && !isDepartmentAdmin)
          _apiService.getDepartments(user: activeUser),
        _apiService.getRejectedDocuments(user: activeUser),
      ]);
      var index = 0;
      if (isUserRole) index++;
      final branches = results[index++] as List<Map<String, dynamic>>;
      final employeeProfile = isUserRole || isBranchAdmin || isDepartmentAdmin
          ? results[index++] as EmployeeProfile
          : null;
      if ((isUserRole || isDepartmentAdmin) &&
          (_nonEmpty(employeeProfile?.branchName) == null ||
              _nonEmpty(employeeProfile?.departmentName) == null)) {
        throw const ApiException(
          'The employee profile must include a branch and department to load rejected documents.',
        );
      }
      var departments = <String>[];
      if (!isSystemAdmin && !isBranchAdmin && !isDepartmentAdmin) {
        departments =
            (results[index++] as List<Map<String, dynamic>>)
                .map(_departmentName)
                .whereType<String>()
                .toSet()
                .toList()
              ..sort();
      }
      final documents = results[index] as List<DocumentModel>;
      final branchNames =
          branches.map(_branchNameFrom).whereType<String>().toSet().toList()
            ..sort();
      final profileBranch = _nonEmpty(employeeProfile?.branchName);
      if (profileBranch != null &&
          !branchNames.any(
            (branch) => branch.toLowerCase() == profileBranch.toLowerCase(),
          )) {
        branchNames.add(profileBranch);
        branchNames.sort();
      }
      if (isBranchAdmin && profileBranch != null) {
        Map<String, dynamic>? branch;
        for (final row in branches) {
          if (_branchNameFrom(row)?.trim().toLowerCase() ==
              profileBranch.toLowerCase()) {
            branch = row;
            break;
          }
        }
        final branchId =
            employeeProfile?.branchId ??
            (branch == null ? null : _branchId(branch));
        if (branchId == null) {
          throw const ApiException(
            'The employee branch ID is unavailable for rejected documents.',
          );
        }
        final departmentRows = await _apiService.getDepartmentsByBranch(
          user: activeUser,
          branchId: branchId,
        );
        departments =
            departmentRows
                .where((department) {
                  final departmentBranchId = _relatedBranchId(department);
                  if (departmentBranchId != null) {
                    return departmentBranchId == branchId;
                  }
                  final departmentBranchName = _relatedBranchName(department);
                  return departmentBranchName == null ||
                      departmentBranchName.trim().toLowerCase() ==
                          profileBranch.toLowerCase();
                })
                .map(_departmentName)
                .whereType<String>()
                .toSet()
                .toList()
              ..sort();
      }
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _branchName =
            profileBranch ??
            _nonEmpty(activeUser.branchName) ??
            (branches.isEmpty ? null : _branchNameFrom(branches.first));
        _employeeDepartmentName = _nonEmpty(employeeProfile?.departmentName);
        _branches = branchNames;
        _branchRows = branches;
        _departments = departments;
        _documents = documents;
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

  Future<void> _searchRejectedDocuments(
    String branchName,
    String departmentName,
  ) async {
    final user = _activeUser;
    if (user == null) {
      throw const ApiException('The active account role is not available.');
    }
    try {
      final documents = await _apiService.getRejectedDocuments(user: user);
      if (!mounted) return;
      setState(() {
        _branchName = branchName == '*' ? null : branchName;
        _employeeDepartmentName = departmentName == '*' ? null : departmentName;
        _documents = documents;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _onBranchChanged(String branchName) async {
    final user = _activeUser;
    if (user == null) {
      throw const ApiException('The active account role is not available.');
    }
    setState(() {
      _selectedBranchName = branchName;
      _departments = const [];
      _error = null;
    });
    if (branchName == '*') return;

    try {
      final normalizedName = branchName.trim().toLowerCase();
      Map<String, dynamic>? branch;
      for (final row in _branchRows) {
        if (_branchNameFrom(row)?.trim().toLowerCase() == normalizedName) {
          branch = row;
          break;
        }
      }
      final branchId = branch == null ? null : _branchId(branch);
      if (branchId == null) {
        throw const ApiException(
          'A branch ID is unavailable for rejected documents.',
        );
      }
      final departmentRows = await _apiService.getDepartmentsByBranch(
        user: user,
        branchId: branchId,
      );
      final departments = departmentRows.where((department) {
        final departmentBranchId = _relatedBranchId(department);
        if (departmentBranchId != null) {
          return departmentBranchId == branchId;
        }
        final departmentBranchName = _relatedBranchName(department);
        return departmentBranchName == null ||
            departmentBranchName.trim().toLowerCase() ==
                branchName.trim().toLowerCase();
      });
      final departmentNames =
          departments.map(_departmentName).whereType<String>().toSet().toList()
            ..sort();
      if (!mounted || branchName != _selectedBranchName) return;
      setState(() => _departments = departmentNames);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  String? _departmentName(Map<String, dynamic> department) {
    for (final key in const [
      'name',
      'departmentName',
      'departmentMasterName',
      'department',
      'departmentMaster',
    ]) {
      final value = department[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        for (final nestedKey in const [
          'name',
          'departmentName',
          'departmentMasterName',
        ]) {
          final name = value[nestedKey]?.toString().trim();
          if (name != null && name.isNotEmpty) return name;
        }
      }
    }
    return null;
  }

  String? _branchNameFrom(Map<String, dynamic> branch) {
    for (final key in const [
      'branchName',
      'branchMasterName',
      'name',
      'branch',
      'branchMaster',
    ]) {
      final value = branch[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        for (final nestedKey in const [
          'name',
          'branchName',
          'branchMasterName',
        ]) {
          final name = value[nestedKey]?.toString().trim();
          if (name != null && name.isNotEmpty) return name;
        }
      }
    }
    return null;
  }

  String? _branchId(Map<String, dynamic> branch) {
    final value = branch['branch'] ?? branch['branchMaster'];
    if (value is Map<String, dynamic>) {
      for (final key in const [
        'id',
        'branchId',
        'branchID',
        'branchMasterId',
        'branchMasterID',
      ]) {
        final id = value[key]?.toString().trim();
        if (id != null && id.isNotEmpty) return id;
      }
    }
    for (final key in const [
      'id',
      'branchId',
      'branchID',
      'branchMasterId',
      'branchMasterID',
    ]) {
      final id = branch[key]?.toString().trim();
      if (id != null && id.isNotEmpty) return id;
    }
    return null;
  }

  String? _relatedBranchId(Map<String, dynamic> department) {
    final branch =
        department['branch'] ??
        department['branchMaster'] ??
        department['branchDetails'];
    if (branch is Map<String, dynamic>) {
      return _branchId(branch);
    }
    for (final key in const [
      'branchId',
      'branchID',
      'branchMasterId',
      'branchMasterID',
    ]) {
      final id = department[key]?.toString().trim();
      if (id != null && id.isNotEmpty) return id;
    }
    return null;
  }

  String? _relatedBranchName(Map<String, dynamic> department) {
    final branch =
        department['branch'] ??
        department['branchMaster'] ??
        department['branchDetails'];
    if (branch is Map<String, dynamic>) return _branchNameFrom(branch);
    for (final key in const ['branchName', 'branchMasterName']) {
      final name = department[key]?.toString().trim();
      if (name != null && name.isNotEmpty) return name;
    }
    return null;
  }

  String? _nonEmpty(String? value) =>
      value?.trim().isNotEmpty == true ? value!.trim() : null;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'Rejected Documents',
      actions: [
        IconButton(
          tooltip: 'Refresh rejected documents',
          onPressed: _isLoading ? null : _loadRejectedData,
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
                    onPressed: _loadRejectedData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : DocumentBrowserScreen(
            title: 'Rejected Documents',
            status: DocumentStatus.rejected,
            documents: _documents,
            branchOptions: widget.user.role == UserRole.user
                ? [_branchName ?? '']
                : ['All branches', ..._branches],
            departmentOptions: widget.user.role == UserRole.user
                ? [_employeeDepartmentName ?? '']
                : ['All departments', ..._departments],
            departmentFilterRequiresBranch:
                widget.user.role == UserRole.systemAdmin ||
                widget.user.role == UserRole.branchAdmin ||
                widget.user.role == UserRole.departmentAdmin,
            includeDocumentDepartmentsInFilter:
                widget.user.role != UserRole.systemAdmin,
            filterDocumentsByScope: widget.user.role != UserRole.user,
            initialBranch: widget.user.role == UserRole.user
                ? _branchName
                : null,
            initialDepartment: widget.user.role == UserRole.user
                ? _employeeDepartmentName
                : null,
            lockBranchFilter: widget.user.role == UserRole.user,
            lockDepartmentFilter: widget.user.role == UserRole.user,
            onBranchChanged:
                widget.user.role == UserRole.systemAdmin ||
                    widget.user.role == UserRole.branchAdmin ||
                    widget.user.role == UserRole.departmentAdmin
                ? _onBranchChanged
                : null,
            onViewDocument: _openDocument,
            showTextSearch: true,
            showFileTypeFilter: false,
            showSearchButton: true,
            onSearch: _searchRejectedDocuments,
          ),
  );

  void _openDocument(DocumentModel document) {
    final headerId = document.headerId;
    if (headerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RejectedDocumentDetailScreen(
          user: widget.user,
          document: document,
          documentHeaderId: headerId,
          apiService: _apiService,
          branchFallback: _branchName,
        ),
      ),
    );
  }
}
