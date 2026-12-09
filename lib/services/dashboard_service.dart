import '../core/constants/app_colors.dart';
import '../models/dashboard_model.dart';
import '../models/user_model.dart';

class DashboardService {
  const DashboardService();

  List<DashboardMetric> metricsFor(UserRole role, DashboardCounts counts) {
    DashboardMetric? metric(String label, String field, int color) {
      final value = counts.count(field);
      if (value == null) return null;
      return DashboardMetric(
        label,
        value,
        '0x${color.toRadixString(16)}',
        color,
      );
    }

    final metrics = switch (role) {
      UserRole.systemAdmin => [
        metric('Total Users', 'totalUser', 0xFF2563EB),
        metric('Total Pending Users', 'totalNullEmployeeType', 0xFFD98A00),
        metric('Total Branches', 'totalBranches', 0xFF2563EB),
        metric('Total Departments', 'totalDepartment', 0xFF7C3AED),
        metric('Total Roles', 'totalRoles', 0xFF2563EB),
        metric('Total Categories', 'totalCategories', 0xFF7C3AED),
        metric('Total File Types', 'totalFilesType', 0xFF0891B2),
        metric('Total Documents', 'totalDocument', 0xFF0891B2),
        metric('Pending Documents', 'totalPendingDocuments', 0xFFD98A00),
        metric('Approved Documents', 'totalApprovedDocuments', 0xFF16A34A),
        metric('Rejected Documents', 'totalRejectedDocuments', 0xFFDC2626),
        metric('Trash Documents', 'trashTotalDoc', AppColors.trash.toARGB32()),
      ],
      UserRole.branchAdmin => [
        metric('Branch Users', 'branchUser', 0xFF2563EB),
        metric('Pending Users', 'nullRoleEmployeeCountForBranch', 0xFFD98A00),
        metric('Departments', 'departmentCountForBranch', 0xFF7C3AED),
        metric('Total Documents', 'totalDocument', 0xFF0891B2),
        metric('Pending Documents', 'totalPendingDocuments', 0xFFD98A00),
        metric('Approved Documents', 'totalApprovedDocuments', 0xFF16A34A),
        metric('Rejected Documents', 'totalRejectedDocuments', 0xFFDC2626),
        metric(
          'Trash Documents',
          'trashTotalDocByBranch',
          AppColors.trash.toARGB32(),
        ),
      ],
      UserRole.departmentAdmin => [
        metric('Department Users', 'departmentUser', 0xFF2563EB),
        metric(
          'Pending Users',
          'nullRoleEmployeeCountForDepartment',
          0xFFD98A00,
        ),
        metric('Total Documents', 'totalDocumentsByDepartmentId', 0xFF0891B2),
        metric(
          'Pending Documents',
          'totalPendingDocumentsByDepartmentId',
          0xFFD98A00,
        ),
        metric(
          'Approved Documents',
          'totalApprovedStatusDocByDepartmentId',
          0xFF16A34A,
        ),
        metric(
          'Rejected Documents',
          'totalRejectedStatusDocByDepartmentId',
          0xFFDC2626,
        ),
        metric(
          'Trash Documents',
          'trashTotalDocByDepartment',
          AppColors.trash.toARGB32(),
        ),
      ],
      UserRole.user => [
        metric('My Documents', 'totalDocumentsById', 0xFF0891B2),
        metric('Pending Documents', 'totalPendingDocumentsById', 0xFFD98A00),
        metric('Approved Documents', 'totalApprovedStatusDocById', 0xFF16A34A),
        metric('Rejected Documents', 'totalRejectedStatusDocById', 0xFFDC2626),
      ],
    };
    return metrics.whereType<DashboardMetric>().toList(growable: false);
  }

  List<GraphData> graphsFor(UserRole role, DashboardCounts counts) {
    final fields = switch (role) {
      UserRole.systemAdmin || UserRole.branchAdmin => const [
        ('Pending', 'totalPendingDocuments'),
        ('Approved', 'totalApprovedDocuments'),
        ('Rejected', 'totalRejectedDocuments'),
        ('Trash', 'trashTotalDoc'),
      ],
      UserRole.departmentAdmin => const [
        ('Pending', 'totalPendingDocumentsByDepartmentId'),
        ('Approved', 'totalApprovedStatusDocByDepartmentId'),
        ('Rejected', 'totalRejectedStatusDocByDepartmentId'),
        ('Trash', 'trashTotalDocByDepartment'),
      ],
      UserRole.user => const [
        ('Pending', 'totalPendingDocumentsById'),
        ('Approved', 'totalApprovedStatusDocById'),
        ('Rejected', 'totalRejectedStatusDocById'),
      ],
    };
    final labels = <String>[];
    final values = <double>[];
    for (final (label, field) in fields) {
      final value = counts.count(field);
      if (value != null) {
        labels.add(label);
        values.add(value.toDouble());
      }
    }
    if (values.isEmpty) return const [];
    return [
      GraphData(
        title: 'Document status distribution',
        labels: labels,
        values: values,
        chartType: GraphChartType.doughnut,
      ),
    ];
  }
}
