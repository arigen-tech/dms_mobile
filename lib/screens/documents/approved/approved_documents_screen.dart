import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/centered_feedback.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/empty_state.dart';
import '../../settings/notification_screen.dart';
import '../upload_documents_screen.dart';
import 'approved_document_detail_screen.dart';
import 'share_document_dialog.dart';

class ApprovedDocumentsScreen extends StatefulWidget {
  const ApprovedDocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
  });

  final UserModel user;
  final ApiService? apiService;

  @override
  State<ApprovedDocumentsScreen> createState() =>
      _ApprovedDocumentsScreenState();
}

class _ApprovedDocumentsScreenState extends State<ApprovedDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  List<DocumentModel> _documents = const [];
  String? _error;
  bool _isLoading = true;
  final Set<String> _loadingShareIds = {};
  final Set<String> _loadingTrashIds = {};
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadApprovedDocuments();
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadApprovedDocuments() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (widget.user.role == UserRole.user) {
        await _apiService.getActiveRole(user: widget.user);
      }
      final documents = await _apiService.getApprovedDocuments(
        user: widget.user,
      );
      if (!mounted) return;
      setState(() {
        _documents = documents;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final documents = _documents
        .where((document) {
          return query.isEmpty ||
              '${document.id} ${document.title} ${document.subject} ${document.category}'
                  .toLowerCase()
                  .contains(query);
        })
        .toList(growable: false);

    return Scaffold(
      appBar: DmsAppBar(
        title: 'Approved Documents',
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NotificationScreen(
                  user: widget.user,
                  apiService: _apiService,
                ),
              ),
            ),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Refresh approved documents',
            onPressed: _isLoading ? null : _loadApprovedDocuments,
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
                      onPressed: _loadApprovedDocuments,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Search approved documents',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: documents.isEmpty
                      ? EmptyState(
                          title: _documents.isEmpty
                              ? 'No approved documents'
                              : 'No matching documents',
                          message: _documents.isEmpty
                              ? 'Approved documents will appear here.'
                              : 'Try another file number, title, subject, or category.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                          itemCount: documents.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) => _documentCard(
                            context,
                            index + 1,
                            documents[index],
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _documentCard(
    BuildContext context,
    int serialNumber,
    DocumentModel document,
  ) {
    final theme = Theme.of(context);
    final trashLoadingId = document.headerId ?? document.id;
    final isTrashLoading = _loadingTrashIds.contains(trashLoadingId);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.approved.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.description_outlined,
                    color: AppColors.approved,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        document.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'File No. ${document.id}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.approved.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Approved',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.approved,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _infoChip(
                  context,
                  icon: Icons.subject_outlined,
                  label: 'Subject',
                  value: document.subject,
                ),
                _infoChip(
                  context,
                  icon: Icons.category_outlined,
                  label: 'Category',
                  value: document.category,
                ),
                _infoChip(
                  context,
                  icon: Icons.attach_file,
                  label: 'Attachments',
                  value: '${document.attachmentCount}',
                ),
                _infoChip(
                  context,
                  icon: Icons.format_list_numbered,
                  label: 'SN',
                  value: '$serialNumber',
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _openDocumentDetails(document),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('View'),
                ),
                if (widget.user.role == UserRole.user)
                  TextButton.icon(
                    onPressed: () => _editDocument(document),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
                TextButton.icon(
                  onPressed: _loadingShareIds.contains(document.headerId)
                      ? null
                      : () => _showDocumentShares(document),
                  icon: _loadingShareIds.contains(document.headerId)
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.share_outlined),
                  label: const Text('Share'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Move to trash',
                  onPressed: isTrashLoading
                      ? null
                      : () => _moveToTrash(document),
                  icon: isTrashLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    final shownValue = value.trim().isEmpty ? '—' : value;
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: AppColors.textSecondary),
          ),
          Flexible(
            child: Text(
              shownValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openDocumentDetails(DocumentModel document) async {
    final headerId = document.headerId;
    if (headerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }
    final movedToTrash = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ApprovedDocumentDetailScreen(
          user: widget.user,
          document: document,
          documentHeaderId: headerId,
          apiService: _apiService,
        ),
      ),
    );
    if (movedToTrash == true && mounted) {
      await _loadApprovedDocuments();
      if (mounted) {
        showCenteredFeedback(context, message: 'Document moved to trash.');
      }
    }
  }

  Future<void> _editDocument(DocumentModel document) async {
    final headerId = document.headerId;
    if (headerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => UploadDocumentsScreen(
          user: widget.user,
          apiService: _apiService,
          documentHeaderId: headerId,
        ),
      ),
    );
    if (updated == true && mounted) await _loadApprovedDocuments();
  }

  Future<void> _showDocumentShares(DocumentModel document) async {
    final headerId = document.headerId;
    if (headerId == null || int.tryParse(headerId) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }
    setState(() => _loadingShareIds.add(headerId));
    try {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => ShareDocumentDialog(
          document: document,
          user: widget.user,
          apiService: _apiService,
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingShareIds.remove(headerId));
    }
  }

  Future<void> _moveToTrash(DocumentModel document) async {
    final documentHeaderId = document.headerId;
    if (documentHeaderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }
    final loadingId = document.headerId ?? document.id;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Move document to trash?'),
        content: Text('Move "${document.title}" to trash?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Move to trash'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loadingTrashIds.add(loadingId));
    try {
      await _apiService.setDocumentTrashStatusForDocument(
        user: widget.user,
        documentHeaderId: documentHeaderId,
        documentDetailIds: document.documentDetailIds,
        isDeleted: true,
      );
      if (!mounted) return;
      await _loadApprovedDocuments();
      if (mounted) {
        showCenteredFeedback(context, message: 'Document moved to trash.');
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _loadingTrashIds.remove(loadingId));
    }
  }
}
