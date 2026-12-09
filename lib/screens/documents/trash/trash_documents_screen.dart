import 'package:flutter/material.dart';

import '../../../models/document_model.dart';
import '../../../models/dashboard_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/centered_feedback.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../document_browser.dart';
import '../../settings/notification_screen.dart';
import 'trash_document_detail_screen.dart';

class TrashDocumentsScreen extends StatefulWidget {
  const TrashDocumentsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<TrashDocumentsScreen> createState() => _TrashDocumentsScreenState();
}

class _TrashDocumentsScreenState extends State<TrashDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  List<DocumentModel> _documents = const [];
  List<AppNotification> _notifications = const [];
  Set<String> _restoringDocumentIds = const {};
  UserModel? _activeUser;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadTrash();
  }

  @override
  void didUpdateWidget(covariant TrashDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadTrash();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadTrash() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final results = await Future.wait<dynamic>([
        _apiService.getNotifications(user: activeUser),
        _apiService.getDashboardCounts(user: activeUser),
        _apiService.getTrashDocuments(user: activeUser),
      ]);
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _notifications = results[0] as List<AppNotification>;
        _documents = results[2] as List<DocumentModel>;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || user != widget.user) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'Trash',
      actions: [
        IconButton(
          tooltip: 'Notifications ($_unreadNotificationCount unread)',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NotificationScreen(
                user: _activeUser ?? widget.user,
                apiService: _apiService,
              ),
            ),
          ),
          icon: Badge(
            isLabelVisible: _unreadNotificationCount > 0,
            label: Text('$_unreadNotificationCount'),
            child: const Icon(Icons.notifications_outlined),
          ),
        ),
        IconButton(
          tooltip: 'Refresh trash documents',
          onPressed: _isLoading ? null : _loadTrash,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _loadTrash,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : DocumentBrowserScreen(
            title: 'Trash',
            status: DocumentStatus.trash,
            documents: _documents,
            onViewDocument: _openDocument,
            onRestoreDocument: _restoreDocument,
            loadingRestoreIds: _restoringDocumentIds,
            showTextSearch: true,
            showFileTypeFilter: false,
            showBranchFilter: false,
            showDepartmentFilter: false,
            showFileNameFilter: false,
            showSearchButton: true,
            onSearch: (_, _) => _loadTrash(),
          ),
  );

  int get _unreadNotificationCount =>
      _notifications.where((notification) => !notification.isRead).length;

  Future<void> _restoreDocument(DocumentModel document) async {
    final documentDetailId = document.trashStatusId ?? document.headerId;
    if (documentDetailId == null) {
      showCenteredFeedback(
        context,
        message: 'This trash item has no valid document detail ID.',
        isError: true,
      );
      return;
    }
    if (_restoringDocumentIds.contains(documentDetailId)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore document?'),
        content: Text(
          'Restore "${document.title}" from trash? '
          'It will be removed from the Trash list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-trash-row-restore'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore document'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _restoringDocumentIds = {..._restoringDocumentIds, documentDetailId};
    });
    try {
      await _apiService.setDocumentTrashStatus(
        user: _activeUser ?? widget.user,
        documentDetailId: documentDetailId,
        isDeleted: false,
      );
      if (!mounted) return;
      await _loadTrash();
      if (mounted) {
        showCenteredFeedback(context, message: 'Document restored from trash.');
      }
    } on ApiException catch (error) {
      if (mounted) {
        showCenteredFeedback(context, message: error.message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _restoringDocumentIds = {..._restoringDocumentIds}
            ..remove(documentDetailId);
        });
      }
    }
  }

  Future<void> _openDocument(DocumentModel document) async {
    final documentDetailId = document.trashStatusId ?? document.headerId;
    final documentHeaderId = document.headerId ?? documentDetailId;
    if (documentDetailId == null || documentHeaderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This trash item has no valid document detail ID.'),
        ),
      );
      return;
    }
    final restored = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TrashDocumentDetailScreen(
          user: _activeUser ?? widget.user,
          document: document,
          documentHeaderId: documentHeaderId,
          documentDetailId: documentDetailId,
          apiService: _apiService,
        ),
      ),
    );
    if (restored == true && mounted) {
      await _loadTrash();
      if (mounted) {
        showCenteredFeedback(context, message: 'Document restored from trash.');
      }
    }
  }
}
