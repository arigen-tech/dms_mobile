import 'package:flutter/material.dart';
import '../../../models/user_model.dart';
import '../../../widgets/dashboard/dashboard_content.dart';

class UserDashboard extends StatelessWidget {
  const UserDashboard({
    super.key,
    required this.user,
    this.allowedMenuUrls = const {},
    this.graphBottomNavigationBar,
  });
  final UserModel user;
  final Set<String> allowedMenuUrls;
  final Widget? graphBottomNavigationBar;

  @override
  Widget build(BuildContext context) => DashboardContent(
    user: user,
    role: UserRole.user,
    allowedMenuUrls: allowedMenuUrls,
    graphBottomNavigationBar: graphBottomNavigationBar,
  );
}
