import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import 'download_reports_screen.dart';

class ArchiveReportsScreen extends StatelessWidget {
  const ArchiveReportsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  Widget build(BuildContext context) => DownloadReportsScreen(
    user: user,
    apiService: apiService,
    title: 'Archive Reports',
    actionType: 'ARCHIVE',
    fileReportActionType: 'ARCHIVE',
    searchOnLoad: false,
  );
}
