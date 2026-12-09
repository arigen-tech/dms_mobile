import 'package:flutter/material.dart';
import '../../widgets/common/dms_app_bar.dart';
import '../../widgets/common/page_header.dart';

import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../../navigation/role_navigation.dart';
import '../../services/api/api_service.dart';

class UsersManagementScreen extends StatefulWidget {
  const UsersManagementScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<UsersManagementScreen> createState() => _UsersManagementScreenState();
}

class _UsersManagementScreenState extends State<UsersManagementScreen> {
  static const _allBranches = '*';

  late final ApiService _apiService;
  late final bool _ownsApiService;
  UserModel? _activeUser;
  List<Map<String, dynamic>> _branches = const [];
  List<Map<String, dynamic>> _employees = const [];
  List<Map<String, dynamic>> _roles = const [];
  String? _employeeBranchName;
  String? _employeeDepartmentName;
  final Set<String> _updatingEmployeeIds = {};
  String _selectedBranchId = _allBranches;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadPendingUsers();
  }

  @override
  void didUpdateWidget(covariant UsersManagementScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadPendingUsers();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadPendingUsers() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final isBranchAdmin = activeUser.role == UserRole.branchAdmin;
      final isScopedAdmin =
          isBranchAdmin || activeUser.role == UserRole.departmentAdmin;
      final isDepartmentAdmin = activeUser.role == UserRole.departmentAdmin;
      final results = await Future.wait<dynamic>([
        isBranchAdmin || activeUser.role == UserRole.systemAdmin
            ? _apiService.getAllBranches(user: activeUser)
            : _apiService.getActiveRoleBranches(user: activeUser),
        _apiService.getPendingEmployeesByBranch(user: activeUser),
        _apiService.getActiveEmployeeRoles(user: activeUser),
        if (isScopedAdmin) _apiService.getEmployeeProfile(user: activeUser),
      ]);
      final branches = results[0] as List<Map<String, dynamic>>;
      final employees = results[1] as List<Map<String, dynamic>>;
      final profile = isScopedAdmin ? results[3] as EmployeeProfile : null;
      final branchId =
          profile?.branchId ?? _branchIdForName(branches, profile?.branchName);
      final branchOptions = [...branches];
      if (isDepartmentAdmin &&
          profile?.branchName?.trim().isNotEmpty == true &&
          !branchOptions.any(
            (branch) =>
                (branchId != null && _branchCatalogId(branch) == branchId) ||
                (_branchCatalogId(branch) != null &&
                    _text(branch, const [
                          'name',
                          'branchName',
                        ])?.toLowerCase() ==
                        profile!.branchName!.trim().toLowerCase()),
          )) {
        branchOptions.add({
          'id': branchId ?? profile!.branchName!.trim(),
          'branchName': profile!.branchName,
        });
      }
      if (isDepartmentAdmin &&
          (profile?.branchName?.trim().isNotEmpty != true ||
              profile?.departmentName?.trim().isNotEmpty != true)) {
        throw const ApiException(
          'The employee profile must include a branch and department for user management.',
        );
      }
      if (isBranchAdmin &&
          (branchId == null ||
              !branches.any(
                (branch) => _branchCatalogId(branch) == branchId,
              ))) {
        throw const ApiException(
          'The employee branch is not available for user management.',
        );
      }
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _branches = branchOptions;
        _employees = employees;
        _roles = results[2] as List<Map<String, dynamic>>;
        _employeeBranchName = profile?.branchName;
        _employeeDepartmentName = profile?.departmentName;
        _selectedBranchId = isScopedAdmin
            ? branchId ??
                  (isDepartmentAdmin ? profile?.branchName?.trim() : null) ??
                  _allBranches
            : _allBranches;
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

  String? _branchIdForName(
    List<Map<String, dynamic>> branches,
    String? branchName,
  ) {
    final normalizedName = branchName?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final branch in branches) {
      if (_text(branch, const ['name', 'branchName'])?.toLowerCase() ==
          normalizedName) {
        return _branchCatalogId(branch);
      }
    }
    return null;
  }

  Future<void> _assignRole(Map<String, dynamic> employee, int roleId) async {
    final employeeId = _employeeId(employee);
    final activeUser = _activeUser;
    final selectedRole = _roles.where((role) => _roleId(role) == roleId);
    if (employeeId == null || activeUser == null) {
      _showMessage('This employee does not have a valid ID.');
      return;
    }
    if (selectedRole.isEmpty) {
      _showMessage('The selected role is no longer available.');
      return;
    }
    setState(() => _updatingEmployeeIds.add(employeeId));
    try {
      await _apiService.updateEmployeeRole(
        user: activeUser,
        employeeId: employeeId,
        roleId: roleId,
      );
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
      if (mounted) {
        setState(() => _updatingEmployeeIds.remove(employeeId));
      }
      return;
    }

    try {
      final employees = await _apiService.getPendingEmployeesByBranch(
        user: activeUser,
      );
      if (!mounted) return;
      setState(() => _employees = employees);
      _showMessage('Role assigned successfully.');
    } on ApiException catch (error) {
      if (mounted) {
        _showMessage(
          'Role assigned, but the pending list could not be refreshed: '
          '${error.message}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _updatingEmployeeIds.remove(employeeId));
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String? _employeeId(Map<String, dynamic> employee) {
    final value = employee['id'] ?? employee['employeePrimaryId'];
    if (value is String || value is num) {
      final id = value.toString().trim();
      if ((int.tryParse(id) ?? 0) > 0) return id;
    }
    return null;
  }

  int? _roleId(Map<String, dynamic> role) {
    final value = role['id'] ?? role['roleId'];
    if (value is String || value is num) {
      final id = int.tryParse(value.toString());
      if (id != null && id > 0) return id;
    }
    return null;
  }

  String _roleName(Map<String, dynamic> role) =>
      _text(role, const ['role', 'roleName', 'name']) ?? 'Unnamed role';

  String _employeeRole(Map<String, dynamic> employee) {
    final role = employee['role'];
    if (role is Map<String, dynamic>) return _roleName(role);
    if (role is String && role.trim().isNotEmpty) return role.trim();
    return 'No Role';
  }

  String? _branchId(Map<String, dynamic> employee) {
    final branch = employee['branch'] ?? employee['branchMaster'];
    if (branch is Map<String, dynamic>) {
      return _text(branch, const ['id', 'branchId', 'branchID']);
    }
    return _text(employee, const ['branchId', 'branchID']);
  }

  String? _branchCatalogId(Map<String, dynamic> branch) =>
      _text(branch, const ['id', 'branchId', 'branchID']);

  String _branchName(Map<String, dynamic> employee) {
    final branch = employee['branch'] ?? employee['branchMaster'];
    if (branch is Map<String, dynamic>) {
      return _text(branch, const ['name', 'branchName']) ?? '—';
    }
    return _text(employee, const ['branchName', 'branch']) ?? '—';
  }

  String _departmentName(Map<String, dynamic> employee) {
    final department = employee['department'] ?? employee['departmentMaster'];
    if (department is Map<String, dynamic>) {
      return _text(department, const ['name', 'departmentName']) ?? '—';
    }
    return _text(employee, const ['departmentName', 'department']) ?? '—';
  }

  String? _text(Map<String, dynamic> values, Iterable<String> keys) {
    for (final key in keys) {
      final value = values[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
    }
    return null;
  }

  String _createdDate(Map<String, dynamic> employee) {
    final value = employee['createdOn'] ?? employee['createdAt'];
    if (value == null) return '—';
    final dateNumber = int.tryParse(value.toString());
    final date = dateNumber != null
        ? DateTime.fromMillisecondsSinceEpoch(dateNumber).toLocal()
        : DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return value.toString();
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  List<Map<String, dynamic>> get _visibleEmployees {
    if (_activeUser?.role == UserRole.departmentAdmin) {
      return _employees
          .where(
            (employee) =>
                _branchName(employee).trim().toLowerCase() ==
                    _employeeBranchName?.trim().toLowerCase() &&
                _departmentName(employee).trim().toLowerCase() ==
                    _employeeDepartmentName?.trim().toLowerCase(),
          )
          .toList(growable: false);
    }
    if (_selectedBranchId == _allBranches) return _employees;
    return _employees
        .where((employee) => _branchId(employee) == _selectedBranchId)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) =>
      RoleNavigation.canManageUsers(widget.user.role)
      ? Scaffold(
          appBar: DmsAppBar(
            title: 'Users Management',
            actions: [
              IconButton(
                tooltip: 'Refresh pending users',
                onPressed: _isLoading ? null : _loadPendingUsers,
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
                          onPressed: _loadPendingUsers,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _buildPendingTable(),
        )
      : Scaffold(
          appBar: const DmsAppBar(title: 'Users Management'),
          body: const Center(
            child: Text('You do not have access to user administration.'),
          ),
        );

  Widget _buildPendingTable() {
    final branchIds = _branches
        .map(_branchCatalogId)
        .whereType<String>()
        .toSet();
    final selectedBranch = branchIds.contains(_selectedBranchId)
        ? _selectedBranchId
        : _allBranches;
    final employees = _visibleEmployees;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: PageHeader(
            title: 'Pending users',
            subtitle: 'Review registrations and assign access roles.',
            icon: Icons.manage_accounts_outlined,
            trailing: CountBadge(
              label: 'AWAITING',
              value: '${employees.length}',
              color: const Color(0xFFD98A00),
            ),
          ),
        ),
        if (_branches.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: DropdownButtonFormField<String>(
              key: ValueKey(selectedBranch),
              initialValue: selectedBranch,
              decoration: const InputDecoration(labelText: 'Branch'),
              items: [
                if (_activeUser?.role != UserRole.departmentAdmin)
                  const DropdownMenuItem(
                    value: _allBranches,
                    child: Text('All branches'),
                  ),
                for (final branch in _branches)
                  if (_branchCatalogId(branch) case final id?)
                    DropdownMenuItem(
                      value: id,
                      child: Text(
                        _text(branch, const ['name', 'branchName']) ??
                            'Branch $id',
                      ),
                    ),
              ],
              onChanged: _activeUser?.role == UserRole.departmentAdmin
                  ? null
                  : (value) => setState(
                      () => _selectedBranchId = value ?? _allBranches,
                    ),
            ),
          ),
        Expanded(
          child: employees.isEmpty
              ? const Center(child: Text('No pending users found.'))
              : SingleChildScrollView(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('SN')),
                        DataColumn(label: Text('Name')),
                        DataColumn(label: Text('Email')),
                        DataColumn(label: Text('Mobile No.')),
                        DataColumn(label: Text('Branch')),
                        DataColumn(label: Text('Department')),
                        DataColumn(label: Text('Created Date')),
                        DataColumn(label: Text('CreatedBy')),
                        DataColumn(label: Text('Role')),
                        DataColumn(label: Text('Assign Role')),
                      ],
                      rows: [
                        for (var index = 0; index < employees.length; index++)
                          _employeeRow(index, employees[index]),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  DataRow _employeeRow(int index, Map<String, dynamic> employee) {
    final employeeId = _employeeId(employee);
    final isUpdating =
        employeeId != null && _updatingEmployeeIds.contains(employeeId);
    final role = employee['role'];
    final currentRoleId = role is Map<String, dynamic> ? _roleId(role) : null;
    final availableRoleIds = _roles.map(_roleId).whereType<int>().toSet();
    final selectedRoleId = availableRoleIds.contains(currentRoleId)
        ? currentRoleId
        : null;
    return DataRow(
      cells: [
        DataCell(Text('${index + 1}')),
        DataCell(Text(_text(employee, const ['name', 'fullName']) ?? '—')),
        DataCell(Text(_text(employee, const ['email', 'emailAddress']) ?? '—')),
        DataCell(Text(_text(employee, const ['mobile', 'mobileNo']) ?? '—')),
        DataCell(Text(_branchName(employee))),
        DataCell(Text(_departmentName(employee))),
        DataCell(Text(_createdDate(employee))),
        DataCell(
          Text(
            _text(
                  employee['createdBy'] is Map<String, dynamic>
                      ? employee['createdBy'] as Map<String, dynamic>
                      : employee,
                  const ['name', 'createdByName'],
                ) ??
                '—',
          ),
        ),
        DataCell(Text(_employeeRole(employee))),
        DataCell(
          isUpdating
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : DropdownButton<int>(
                  hint: const Text('Select Role'),
                  value: selectedRoleId,
                  items: [
                    for (final role in _roles)
                      if (_roleId(role) case final id?)
                        DropdownMenuItem(
                          value: id,
                          child: Text(_roleName(role)),
                        ),
                  ],
                  onChanged: employeeId == null
                      ? null
                      : (roleId) {
                          if (roleId != null) {
                            _assignRole(employee, roleId);
                          }
                        },
                ),
        ),
      ],
    );
  }
}
