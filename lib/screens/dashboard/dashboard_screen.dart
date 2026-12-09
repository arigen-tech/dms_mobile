import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import 'branch_admin/branch_admin_dashboard.dart';
import 'department_admin/department_admin_dashboard.dart';
import 'system_admin/system_admin_dashboard.dart';
import 'user/user_dashboard.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.user,
    this.allowedMenuUrls = const {},
    this.graphBottomNavigationBar,
  });
  final UserModel user;
  final Set<String> allowedMenuUrls;
  final Widget? graphBottomNavigationBar;

  @override
  Widget build(BuildContext context) => switch (user.role) {
    UserRole.systemAdmin => SystemAdminDashboard(
      user: user,
      allowedMenuUrls: allowedMenuUrls,
      graphBottomNavigationBar: graphBottomNavigationBar,
    ),
    UserRole.branchAdmin => BranchAdminDashboard(
      user: user,
      allowedMenuUrls: allowedMenuUrls,
      graphBottomNavigationBar: graphBottomNavigationBar,
    ),
    UserRole.departmentAdmin => DepartmentAdminDashboard(
      user: user,
      allowedMenuUrls: allowedMenuUrls,
      graphBottomNavigationBar: graphBottomNavigationBar,
    ),
    UserRole.user => UserDashboard(
      user: user,
      allowedMenuUrls: allowedMenuUrls,
      graphBottomNavigationBar: graphBottomNavigationBar,
    ),
  };
}
