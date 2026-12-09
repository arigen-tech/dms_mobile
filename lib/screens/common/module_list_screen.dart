import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../widgets/common/dms_app_bar.dart';
import '../../widgets/common/empty_state.dart';

class ModuleListScreen extends StatefulWidget {
  const ModuleListScreen({
    super.key,
    required this.title,
    required this.items,
    this.description,
    this.icon = Icons.description_outlined,
  });

  final String title;
  final List<String> items;
  final String? description;
  final IconData icon;

  @override
  State<ModuleListScreen> createState() => _ModuleListScreenState();
}

class _ModuleListScreenState extends State<ModuleListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final visible = widget.items
        .where((item) => item.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: DmsAppBar(title: widget.title),
      body: Column(
        children: [
          if (widget.description != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(widget.description!),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'Filter this list',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? const EmptyState(title: 'No matching items')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    physics: const ClampingScrollPhysics(),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.accent.withValues(
                            alpha: .1,
                          ),
                          child: Icon(widget.icon, color: AppColors.accent),
                        ),
                        title: Text(visible[index]),
                        subtitle: const Text(
                          'Mock data • ready for API integration',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: Text(visible[index]),
                            content: const Text(
                              'This screen is connected to mock data for now.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
