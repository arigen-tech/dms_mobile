import 'package:flutter/material.dart';
import '../../models/user_model.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key, required this.user, required this.onNavigate});

  final UserModel user;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) => Drawer(
    child: SafeArea(
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            accountName: Text(user.name),
            accountEmail: Text('${user.roleLabel} • ${user.email}'),
            currentAccountPicture: const CircleAvatar(
              child: Icon(Icons.person_outline),
            ),
          ),
          for (final (index, label, icon) in const [
            (0, 'Dashboard', Icons.dashboard_outlined),
            (1, 'Documents', Icons.folder_copy_outlined),
            (2, 'Audit & Reports', Icons.fact_check_outlined),
            (3, 'Profile', Icons.person_outline),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () {
                Navigator.pop(context);
                onNavigate(index);
              },
            ),
        ],
      ),
    ),
  );
}
