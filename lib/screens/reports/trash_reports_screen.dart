import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import 'download_reports_screen.dart';

class TrashReportsScreen extends StatelessWidget {
  const TrashReportsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  Widget build(BuildContext context) => DownloadReportsScreen(
    user: user,
    apiService: apiService,
    title: 'Trash / Untrash Reports',
    actionType: 'TRASH',
    actionTypes: const ['TRASH', 'UNTRASH'],
    searchOnLoad: false,
  );
}
