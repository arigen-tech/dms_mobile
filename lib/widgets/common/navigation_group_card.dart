import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

class NavigationGroupItem {
  const NavigationGroupItem({
    this.key,
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final Key? key;
  final String title;
  final IconData icon;
  final VoidCallback onTap;
}

class NavigationGroupCard extends StatelessWidget {
  const NavigationGroupCard({
    super.key,
    required this.title,
    required this.icon,
    required this.items,
    this.showHeader = true,
  });

  final String title;
  final IconData icon;
  final List<NavigationGroupItem> items;
  final bool showHeader;

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.border),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeader) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${items.length}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
        ],
        for (final item in items)
          ListTile(
            key: item.key,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 3,
            ),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(item.icon, color: AppColors.primary, size: 20),
            ),
            title: Text(
              item.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: const Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary,
            ),
            onTap: item.onTap,
          ),
      ],
    ),
  );
}
