import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../navigation/role_navigation.dart';
import '../common/module_list_screen.dart';
import '../../widgets/common/dms_app_bar.dart';

class OrganisationScreen extends StatelessWidget {
  const OrganisationScreen({super.key, required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) =>
      RoleNavigation.canManageOrganisation(user.role)
      ? const ModuleListScreen(
          title: 'Organisation Management',
          description: 'Manage branches, departments, and office structure.',
          items: [
            'Central Branch',
            'North Branch',
            'South Branch',
            'Finance Department',
            'Legal Department',
            'Human Resources',
            'Operations',
          ],
          icon: Icons.corporate_fare_outlined,
        )
      : const _AccessDeniedScreen();
}

class _AccessDeniedScreen extends StatelessWidget {
  const _AccessDeniedScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const DmsAppBar(title: 'Organisation Management'),
    body: const Center(
      child: Text('Only System Admin can access this module.'),
    ),
  );
}
