import 'package:flutter/material.dart';

import '../../../models/dashboard_model.dart';
import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../document_browser.dart';
import 'pending_document_detail_screen.dart';

class PendingDocumentsScreen extends StatefulWidget {
  const PendingDocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
  });

  final UserModel user;
  final ApiService? apiService;

  @override
  State<PendingDocumentsScreen> createState() => _PendingDocumentsScreenState();
}

class _PendingDocumentsScreenState extends State<PendingDocumentsScreen> {
  static const _allFilter = '*';

  late final ApiService _apiService;
  late final bool _ownsApiService;
  List<DocumentModel> _documents = const [];
  List<String> _departments = const [];
  List<String> _branches = const [];
  List<Map<String, dynamic>> _branchRows = const [];
  Map<String, List<Map<String, dynamic>>> _departmentsByBranchId = const {};
  List<AppNotification> _notifications = const [];
  DashboardCounts? _dashboardCounts;
  UserModel? _activeUser;
  String _selectedBranchName = _allFilter;
  String _selectedDepartmentName = _allFilter;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadPendingData();
  }

  @override
  void didUpdateWidget(covariant PendingDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadPendingData();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadPendingData() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final isDepartmentAdmin = user.role == UserRole.departmentAdmin;
      final isBranchAdmin = user.role == UserRole.branchAdmin;
      final isSystemAdmin = user.role == UserRole.systemAdmin;
      final activeUser = isDepartmentAdmin
          ? await _apiService.getActiveRole(user: user)
          : user;
      final results = await Future.wait<dynamic>([
        if (isDepartmentAdmin) _apiService.getDashboardCounts(user: activeUser),
        _apiService.getEmployeeProfile(user: activeUser),
        isBranchAdmin
            ? _apiService.getAllBranches(user: activeUser)
            : _apiService.getActiveRoleBranches(user: activeUser),
        _apiService.getNotifications(user: activeUser),
        if (!isBranchAdmin && !isSystemAdmin && !isDepartmentAdmin)
          _apiService.getDepartments(user: activeUser),
      ]);
      final offset = isDepartmentAdmin ? 1 : 0;
      final employeeProfile = results[offset] as EmployeeProfile;
      final branchRows = [
        ...(results[1 + offset] as List<Map<String, dynamic>>),
      ];
      final branches =
          branchRows.map(_branchName).whereType<String>().toSet().toList()
            ..sort();
      final profileBranchName = employeeProfile.branchName?.trim();
      final profileDepartmentName = employeeProfile.departmentName?.trim();
      if ((isDepartmentAdmin || isBranchAdmin) &&
          (profileBranchName?.isNotEmpty != true ||
              (isDepartmentAdmin &&
                  profileDepartmentName?.isNotEmpty != true))) {
        throw const ApiException(
          'The employee profile must include its branch and department to load pending documents.',
        );
      }
      if (profileBranchName?.isNotEmpty == true &&
          !branches.any(
            (branch) =>
                branch.toLowerCase() == profileBranchName!.toLowerCase(),
          )) {
        branches.add(profileBranchName!);
        branches.sort();
      }
      final branchId =
          employeeProfile.branchId ??
          _findIdByName(branchRows, profileBranchName, _branchName);
      if (isBranchAdmin || isDepartmentAdmin) {
        if (branchId == null) {
          throw const ApiException(
            'The employee branch ID is unavailable for pending documents.',
          );
        }
        if (!branchRows.any(
          (branch) =>
              _branchId(branch) == branchId &&
              _branchName(branch)?.trim().toLowerCase() ==
                  profileBranchName!.toLowerCase(),
        )) {
          branchRows.add({
            'id': branchId,
            'branchName': profileBranchName ?? 'Branch $branchId',
          });
        }
      }

      Map<String, List<Map<String, dynamic>>> departmentRowsByBranch = {};
      List<String> departments;
      String selectedBranch = _allFilter;
      String selectedDepartment = _allFilter;
      late final List<DocumentModel> documents;
      if (isBranchAdmin) {
        final scopedDepartments = [
          ...await _apiService.getDepartmentsByBranch(
            user: activeUser,
            branchId: branchId!,
          ),
        ];
        departmentRowsByBranch[branchId] = scopedDepartments;
        departments =
            scopedDepartments
                .map(_departmentName)
                .whereType<String>()
                .toSet()
                .toList()
              ..sort();
        selectedBranch = profileBranchName!;
        selectedDepartment = _allFilter;
        documents = await _fetchPendingDocumentsForSelection(
          user: activeUser,
          branchName: selectedBranch,
          departmentName: selectedDepartment,
          branchRows: branchRows,
          departmentRowsByBranch: departmentRowsByBranch,
        );
      } else if (isSystemAdmin) {
        departments = const [];
        documents = await _apiService.getPendingDocuments(user: activeUser);
      } else if (isDepartmentAdmin) {
        departments = const [];
        documents = await _apiService.getPendingDocuments(user: activeUser);
      } else {
        departments =
            (results[3 + offset] as List<Map<String, dynamic>>)
                .map(_departmentName)
                .whereType<String>()
                .toSet()
                .toList()
              ..sort();
        documents = await _apiService.getPendingDocuments(user: activeUser);
      }
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        if (isDepartmentAdmin) {
          _dashboardCounts = results[0] as DashboardCounts;
        } else {
          _dashboardCounts = null;
        }
        _branches = branches;
        _departments = departments;
        _branchRows = branchRows;
        _departmentsByBranchId = departmentRowsByBranch;
        _selectedBranchName = selectedBranch;
        _selectedDepartmentName = selectedDepartment;
        _documents = documents;
        _notifications = results[2 + offset] as List<AppNotification>;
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

  String? _branchName(Map<String, dynamic> branch) {
    for (final key in const ['name', 'branchName', 'branch']) {
      final value = branch[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        final name = value['name']?.toString().trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return null;
  }

  String? _departmentName(Map<String, dynamic> department) {
    for (final key in const ['name', 'departmentName', 'department']) {
      final value = department[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        final name = value['name']?.toString().trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return null;
  }

  String? _branchId(Map<String, dynamic> branch) {
    final value = branch['branch'] ?? branch['branchMaster'];
    if (value is Map<String, dynamic>) {
      return _text(value, const ['id', 'branchId', 'branchID']);
    }
    return _text(branch, const ['id', 'branchId', 'branchID']);
  }

  String? _departmentId(Map<String, dynamic> department) {
    final value = department['department'] ?? department['departmentMaster'];
    if (value is Map<String, dynamic>) {
      return _text(value, const ['id', 'departmentId', 'departmentID']);
    }
    return _text(department, const [
      'id',
      'departmentId',
      'departmentID',
      'departmentMasterId',
    ]);
  }

  String? _text(Map<String, dynamic> row, Iterable<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
    }
    return null;
  }

  String? _findIdByName(
    List<Map<String, dynamic>> rows,
    String? name,
    String? Function(Map<String, dynamic>) getName,
  ) {
    final normalizedName = name?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final row in rows) {
      if (getName(row)?.trim().toLowerCase() == normalizedName) {
        return _branchId(row) ?? _departmentId(row);
      }
    }
    return null;
  }

  Future<Map<String, List<Map<String, dynamic>>>> _loadDepartmentsForBranches(
    Iterable<Map<String, dynamic>> branches,
    UserModel user,
  ) async {
    final departmentRows = await Future.wait(
      branches.map((branch) async {
        final branchId = _branchId(branch);
        if (branchId == null) {
          throw const ApiException(
            'A branch ID is unavailable for pending documents.',
          );
        }
        final departments = await _apiService.getDepartmentsByBranch(
          user: user,
          branchId: branchId,
        );
        return MapEntry(branchId, departments);
      }),
    );
    return Map.fromEntries(departmentRows);
  }

  Future<List<DocumentModel>> _fetchPendingDocumentsForSelection({
    required UserModel user,
    required String branchName,
    required String departmentName,
    required List<Map<String, dynamic>> branchRows,
    required Map<String, List<Map<String, dynamic>>> departmentRowsByBranch,
  }) async {
    final selectedBranches = branchName == _allFilter
        ? branchRows
        : branchRows
              .where(
                (branch) =>
                    _branchName(branch)?.trim().toLowerCase() ==
                    branchName.trim().toLowerCase(),
              )
              .toList(growable: false);
    if (selectedBranches.isEmpty) {
      throw const ApiException(
        'The selected branch is not available for pending documents.',
      );
    }

    final requestPairs = <(String, String)>[];
    for (final branch in selectedBranches) {
      final branchId = _branchId(branch);
      if (branchId == null) {
        throw const ApiException(
          'A branch ID is unavailable for pending documents.',
        );
      }
      final departments =
          departmentRowsByBranch[branchId] ??
          await _apiService.getDepartmentsByBranch(
            user: user,
            branchId: branchId,
          );
      final matchingDepartments = departmentName == _allFilter
          ? departments
          : departments
                .where(
                  (department) =>
                      _departmentName(department)?.trim().toLowerCase() ==
                      departmentName.trim().toLowerCase(),
                )
                .toList(growable: false);
      if (matchingDepartments.isEmpty) {
        if (departmentName != _allFilter && branchName != _allFilter) {
          throw const ApiException(
            'The selected department is not available in this branch.',
          );
        }
        continue;
      }
      for (final department in matchingDepartments) {
        final departmentId = _departmentId(department);
        if (departmentId == null) {
          throw const ApiException(
            'A department ID is unavailable for pending documents.',
          );
        }
        requestPairs.add((branchId, departmentId));
      }
    }
    if (requestPairs.isEmpty && departmentName != _allFilter) {
      throw const ApiException(
        'The selected department is not available for pending documents.',
      );
    }
    final groups = await Future.wait(
      requestPairs.map(
        (pair) => _apiService.getPendingDocuments(
          user: user,
          branchId: pair.$1,
          departmentId: pair.$2,
        ),
      ),
    );
    final documents = <String, DocumentModel>{};
    for (final group in groups) {
      for (final document in group) {
        documents[document.headerId ?? document.id] = document;
      }
    }
    return documents.values.toList(growable: false);
  }

  Future<void> _onBranchChanged(String branchName) async {
    final user = _activeUser;
    if (user == null) {
      throw const ApiException('The active account role is not available.');
    }
    setState(() {
      _error = null;
      _selectedBranchName = branchName;
      _selectedDepartmentName = _allFilter;
      _departments = const [];
    });
    if (branchName == _allFilter && user.role != UserRole.branchAdmin) {
      return;
    }
    try {
      final selectedBranches = branchName == _allFilter
          ? user.role == UserRole.systemAdmin
                ? const <Map<String, dynamic>>[]
                : _branchRows
          : _branchRows
                .where(
                  (branch) =>
                      _branchName(branch)?.trim().toLowerCase() ==
                      branchName.trim().toLowerCase(),
                )
                .toList(growable: false);
      final departmentRowsByBranch = await _loadDepartmentsForBranches(
        selectedBranches,
        user,
      );
      final departments =
          departmentRowsByBranch.values
              .expand((rows) => rows)
              .map(_departmentName)
              .whereType<String>()
              .toSet()
              .toList()
            ..sort();
      if (!mounted || branchName != _selectedBranchName) return;
      setState(() {
        _departmentsByBranchId = departmentRowsByBranch;
        _departments = departments;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  void _onDepartmentChanged(String departmentName) =>
      setState(() => _selectedDepartmentName = departmentName);

  Future<void> _searchPendingDocuments(
    String branchName,
    String departmentName,
  ) async {
    final user = _activeUser;
    if (user == null) {
      throw const ApiException('The active account role is not available.');
    }
    final departmentsByBranch = {..._departmentsByBranchId};
    try {
      if (user.role != UserRole.branchAdmin) {
        final branches = branchName == _allFilter
            ? _branchRows
            : _branchRows
                  .where(
                    (branch) =>
                        _branchName(branch)?.toLowerCase() ==
                        branchName.toLowerCase(),
                  )
                  .toList(growable: false);
        departmentsByBranch.addAll(
          await _loadDepartmentsForBranches(branches, user),
        );
      }
      final documents = await _fetchPendingDocumentsForSelection(
        user: user,
        branchName: branchName,
        departmentName: departmentName,
        branchRows: _branchRows,
        departmentRowsByBranch: departmentsByBranch,
      );
      if (!mounted) return;
      setState(() {
        _selectedBranchName = branchName;
        _selectedDepartmentName = departmentName;
        _error = null;
        _departmentsByBranchId = departmentsByBranch;
        _documents = documents;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  int get _unreadNotificationCount =>
      _notifications.where((notification) => !notification.isRead).length;

  int? get _departmentPendingCount =>
      _dashboardCounts?.count('totalPendingDocumentsByDepartmentId');

  int? get _pendingCount =>
      _departmentPendingCount ??
      (!_isLoading && _error == null ? _documents.length : null);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'Pending Documents',
      subtitle: _pendingCount == null ? null : 'Pending: $_pendingCount',
      actions: [
        IconButton(
          tooltip: 'Notifications ($_unreadNotificationCount unread)',
          onPressed: _showNotifications,
          icon: Badge(
            isLabelVisible: _unreadNotificationCount > 0,
            label: Text('$_unreadNotificationCount'),
            child: const Icon(Icons.notifications_outlined),
          ),
        ),
        IconButton(
          tooltip: 'Refresh pending documents',
          onPressed: _isLoading ? null : _loadPendingData,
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
                    onPressed: _loadPendingData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : Column(
            children: [
              Expanded(
                child: DocumentBrowserScreen(
                  title: 'Pending Documents',
                  status: DocumentStatus.pending,
                  documents: _documents,
                  showHeader: false,
                  branchOptions: ['All branches', ..._branches],
                  departmentOptions:
                      widget.user.role == UserRole.systemAdmin ||
                          widget.user.role == UserRole.departmentAdmin
                      ? ['All departments', ..._departments]
                      : _departments,
                  departmentFilterRequiresBranch:
                      widget.user.role == UserRole.systemAdmin ||
                      widget.user.role == UserRole.branchAdmin ||
                      widget.user.role == UserRole.departmentAdmin,
                  includeDocumentDepartmentsInFilter:
                      widget.user.role != UserRole.systemAdmin,
                  filterDocumentsByScope:
                      widget.user.role != UserRole.departmentAdmin,
                  initialBranch: null,
                  initialDepartment:
                      widget.user.role == UserRole.branchAdmin &&
                          _selectedDepartmentName != _allFilter
                      ? _selectedDepartmentName
                      : null,
                  onBranchChanged:
                      widget.user.role == UserRole.branchAdmin ||
                          widget.user.role == UserRole.systemAdmin ||
                          widget.user.role == UserRole.departmentAdmin
                      ? _onBranchChanged
                      : null,
                  onDepartmentChanged:
                      widget.user.role == UserRole.branchAdmin ||
                          widget.user.role == UserRole.systemAdmin ||
                          widget.user.role == UserRole.departmentAdmin
                      ? _onDepartmentChanged
                      : null,
                  onViewDocument: _openDocument,
                  showTextSearch: true,
                  showFileTypeFilter: false,
                  showFileNameFilter: false,
                  showSearchButton: true,
                  onSearch: _searchPendingDocuments,
                ),
              ),
            ],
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
        builder: (_) => PendingDocumentDetailScreen(
          user: _activeUser ?? widget.user,
          document: document,
          documentHeaderId: headerId,
          apiService: _apiService,
        ),
      ),
    );
  }

  void _showNotifications() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notifications'),
        content: _notifications.isEmpty
            ? const Text('No notifications')
            : SizedBox(
                width: 360,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _notifications.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final notification = _notifications[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        notification.isRead
                            ? Icons.notifications_none
                            : Icons.notifications_active_outlined,
                      ),
                      title: Text(notification.title),
                      subtitle: Text(notification.message),
                    );
                  },
                ),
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
}
