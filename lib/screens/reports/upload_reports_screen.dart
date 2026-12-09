import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import 'download_reports_screen.dart';

class UploadReportsScreen extends StatelessWidget {
  const UploadReportsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  static const _uploadActionTypes = ['UPLOAD', 'APPROVE', 'REJECT'];

  @override
  Widget build(BuildContext context) => DownloadReportsScreen(
    user: user,
    apiService: apiService,
    title: 'Uploaded Document',
    actionTypes: _uploadActionTypes,
    fileReportActionType: 'UPLOAD',
    loadReportContext: true,
    lockBranchFilter:
        user.role == UserRole.branchAdmin || user.role == UserRole.user,
    lockDepartmentFilter: user.role == UserRole.user,
  );
}
