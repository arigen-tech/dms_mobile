import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import 'download_reports_screen.dart';

class AuditReportsScreen extends StatelessWidget {
  const AuditReportsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  static const _actionTypes = [
    'UPLOAD',
    'DOWNLOAD',
    'ARCHIVE',
    'RETRIEVE',
    'TRASH',
    'UNTRASH',
    'APPROVE',
    'REJECT',
    'VIEW',
  ];

  @override
  Widget build(BuildContext context) => DownloadReportsScreen(
    user: user,
    apiService: apiService,
    title: 'Audit Reports',
    actionTypes: _actionTypes,
    fileReportActionType: 'UPLOAD',
    searchOnLoad: false,
  );
}
