import 'package:flutter/material.dart';
import '../common/module_list_screen.dart';

class WorkflowControlsScreen extends StatelessWidget {
  const WorkflowControlsScreen({super.key});
  @override
  Widget build(BuildContext context) => const ModuleListScreen(
    title: 'Workflow & Controls',
    description: 'Review approval stages and organisation controls.',
    items: [
      'Document approval workflow',
      'Role permissions',
      'Notification rules',
      'Retention controls',
    ],
    icon: Icons.account_tree_outlined,
  );
}
