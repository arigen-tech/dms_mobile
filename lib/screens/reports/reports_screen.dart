import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../navigation/role_navigation.dart';
import '../../widgets/common/navigation_group_card.dart';
import '../../widgets/common/page_header.dart';
import '../audit/audit_form_screen.dart';
import 'archive_reports_screen.dart';
import 'audit_reports_screen.dart';
import 'download_reports_screen.dart';
import 'retry_reports_screen.dart';
import 'trash_reports_screen.dart';
import 'upload_reports_screen.dart';
import 'user_reports_screen.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.user, this.allowedMenuUrls});
  final UserModel user;
  final Set<String>? allowedMenuUrls;

  @override
  Widget build(BuildContext context) {
    final dynamicMenu = allowedMenuUrls;
    final isSystemAdmin = user.role == UserRole.systemAdmin;
    final canViewUserReports = RoleNavigation.canViewUserReports(user.role);
    final canViewAuditForm =
        isSystemAdmin ||
        user.role == UserRole.user ||
        dynamicMenu == null ||
        dynamicMenu.contains('/audit-form');
    final canViewDocumentReports =
        isSystemAdmin ||
        user.role == UserRole.user ||
        dynamicMenu == null ||
        dynamicMenu.contains('/documentreport');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const PageHeader(
          title: 'Audit & Reports',
          subtitle: 'Review document activity and open your reporting tools.',
          icon: Icons.analytics_outlined,
        ),
        const SizedBox(height: 16),
        if ((dynamicMenu == null || isSystemAdmin) &&
            user.role != UserRole.user) ...[
          _groupCard(
            context,
            keyName: 'audit-form',
            title: 'Audit Form',
            showHeader: false,
            items: [
              ('Audit Form', Icons.edit_note, AuditFormScreen(user: user)),
            ],
          ),
          _groupCard(
            context,
            keyName: 'document-reports',
            title: 'Document Report',
            items: [
              (
                'Upload Reports',
                Icons.upload_file,
                UploadReportsScreen(user: user),
              ),
              (
                'Archive Reports',
                Icons.archive_outlined,
                ArchiveReportsScreen(user: user),
              ),
              (
                'Download Reports',
                Icons.download_outlined,
                DownloadReportsScreen(user: user),
              ),
              (
                'Retrieve Reports',
                Icons.refresh,
                RetryReportsScreen(user: user),
              ),
              (
                'Trash / Untrash Reports',
                Icons.delete_outline,
                TrashReportsScreen(user: user),
              ),
              (
                'Audit Reports',
                Icons.fact_check_outlined,
                AuditReportsScreen(user: user),
              ),
            ],
          ),
        ] else ...[
          if (canViewAuditForm)
            _groupCard(
              context,
              keyName: 'audit-form',
              title: 'Audit Form',
              showHeader: false,
              items: [
                ('Audit Form', Icons.edit_note, AuditFormScreen(user: user)),
              ],
            ),
          if (canViewDocumentReports)
            _groupCard(
              context,
              keyName: 'document-reports',
              title: 'Document Report',
              items: [
                (
                  'Uploaded Document',
                  Icons.upload_file,
                  UploadReportsScreen(user: user),
                ),
              ],
            ),
        ],
        if (canViewUserReports)
          _groupCard(
            context,
            keyName: 'user-reports',
            title: 'User Reports',
            showHeader: false,
            items: [
              (
                'User Reports',
                Icons.people_outline,
                UserReportsScreen(user: user),
              ),
            ],
          ),
      ],
    );
  }

  Widget _groupCard(
    BuildContext context, {
    required String keyName,
    required String title,
    required List<(String, IconData, Widget)> items,
    bool showHeader = true,
  }) => NavigationGroupCard(
    key: ValueKey('reports-group-$keyName'),
    title: title,
    icon: Icons.folder_copy_outlined,
    showHeader: showHeader,
    items: [
      for (var index = 0; index < items.length; index++)
        NavigationGroupItem(
          key: ValueKey('reports-item-$keyName-$index'),
          title: items[index].$1,
          icon: items[index].$2,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => items[index].$3)),
        ),
    ],
  );
}
