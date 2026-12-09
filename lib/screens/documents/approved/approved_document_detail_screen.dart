import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../services/attachment_opener.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/document_detail_content.dart';
import 'share_document_dialog.dart';

class ApprovedDocumentDetailScreen extends StatefulWidget {
  const ApprovedDocumentDetailScreen({
    super.key,
    required this.user,
    required this.document,
    required this.documentHeaderId,
    required this.apiService,
  });

  final UserModel user;
  final DocumentModel document;
  final String documentHeaderId;
  final ApiService apiService;

  @override
  State<ApprovedDocumentDetailScreen> createState() =>
      _ApprovedDocumentDetailScreenState();
}

class _ApprovedDocumentDetailScreenState
    extends State<ApprovedDocumentDetailScreen> {
  Uint8List? _qrCode;
  List<Map<String, dynamic>> _shares = const [];
  String? _error;
  String? _qrError;
  bool _isLoading = true;
  bool _isQrLoading = true;
  bool _isSharing = false;
  bool _isMovingToTrash = false;
  final Set<String> _loadingAttachments = {};

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _qrError = null;
      _qrCode = null;
    });
    await Future.wait<void>([_loadQrCode(), _loadShares()]);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadQrCode() async {
    setState(() {
      _isQrLoading = true;
      _qrError = null;
    });
    try {
      final bytes = await widget.apiService.getDocumentQrCode(
        user: widget.user,
        documentHeaderId: widget.documentHeaderId,
      );
      if (!mounted) return;
      setState(() {
        _qrCode = bytes;
        _isQrLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _qrError = error.message;
        _isQrLoading = false;
      });
    }
  }

  Future<void> _loadShares() async {
    try {
      final shares = await widget.apiService.getDocumentShares(
        user: widget.user,
        documentHeaderId: widget.documentHeaderId,
      );
      if (!mounted) return;
      setState(() => _shares = shares);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: widget.document.title,
      actions: [
        IconButton(
          tooltip: 'Refresh document details',
          onPressed: _isLoading ? null : _loadDetails,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : DocumentDetailContent(
            title: widget.document.title,
            fileNumber: widget.document.id,
            subtitle: 'Approved document information and attachments.',
            icon: Icons.verified_outlined,
            statusLabel: 'Approved',
            statusColor: AppColors.approved,
            fileCount: widget.document.attachmentCount,
            fields: [
              DocumentDetailField(
                label: 'Branch',
                value: widget.document.branch,
                icon: Icons.account_tree_outlined,
              ),
              DocumentDetailField(
                label: 'Department',
                value: widget.document.department,
                icon: Icons.business_outlined,
              ),
              DocumentDetailField(
                label: 'File No.',
                value: widget.document.id,
                icon: Icons.tag_outlined,
              ),
              DocumentDetailField(
                label: 'Uploaded Date',
                value: formatDocumentDateTime(widget.document.updatedAt),
                icon: Icons.calendar_today_outlined,
              ),
              DocumentDetailField(
                label: 'Uploaded By',
                value: widget.document.owner,
                icon: Icons.person_outline,
              ),
              DocumentDetailField(
                label: 'Subject',
                value: widget.document.subject,
                icon: Icons.subject_outlined,
              ),
              DocumentDetailField(
                label: 'Category',
                value: widget.document.category,
                icon: Icons.category_outlined,
              ),
            ],
            qrContent: _qrContent(),
            attachments: widget.document.attachments
                .map(_attachmentTile)
                .toList(growable: false),
            afterAttachments: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('approved-detail-share'),
                    onPressed: _isSharing ? null : _shareDocument,
                    icon: _isSharing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.share_outlined),
                    label: const Text('Share'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('approved-detail-trash'),
                    onPressed: _isMovingToTrash ? null : _moveToTrash,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.trash,
                      side: BorderSide(
                        color: AppColors.trash.withValues(alpha: 0.5),
                      ),
                    ),
                    icon: _isMovingToTrash
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline),
                    label: const Text('Move to trash'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Shares',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (_error != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: const Text('Could not load shares'),
                    subtitle: Text(_error!),
                    trailing: IconButton(
                      tooltip: 'Retry loading shares',
                      onPressed: _loadShares,
                      icon: const Icon(Icons.refresh),
                    ),
                  ),
                )
              else
                ..._shares.map(_shareTile),
            ],
          ),
  );

  Future<void> _shareDocument() async {
    if (int.tryParse(widget.documentHeaderId) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }

    setState(() => _isSharing = true);
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => ShareDocumentDialog(
          document: widget.document,
          user: widget.user,
          apiService: widget.apiService,
        ),
      );
      if (mounted) await _loadShares();
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _moveToTrash() async {
    if (int.tryParse(widget.documentHeaderId) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document has no valid numeric header ID.'),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Move document to trash?'),
        content: Text('Move "${widget.document.title}" to trash?'),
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

    setState(() => _isMovingToTrash = true);
    try {
      await widget.apiService.setDocumentTrashStatusForDocument(
        user: widget.user,
        documentHeaderId: widget.documentHeaderId,
        documentDetailIds: widget.document.documentDetailIds,
        isDeleted: true,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isMovingToTrash = false);
    }
  }

  Widget _qrContent() {
    if (_isQrLoading) {
      return const SizedBox(
        width: 144,
        height: 144,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_qrError != null) {
      return Column(
        children: [
          Text(_qrError!, textAlign: TextAlign.center),
          TextButton.icon(
            onPressed: _loadQrCode,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry QR code'),
          ),
        ],
      );
    }
    return Image.memory(
      _qrCode!,
      width: 144,
      height: 144,
      errorBuilder: (_, _, _) => const Text('Could not display the QR code.'),
    );
  }

  Widget _shareTile(Map<String, dynamic> share) {
    final recipient = _firstText(share, const [
      'employeeName',
      'recipientName',
      'sharedWithName',
      'name',
      'email',
      'username',
    ]);
    final details = share.entries
        .where(
          (entry) =>
              entry.value != null &&
              entry.key.toLowerCase() != 'id' &&
              entry.key.toLowerCase() != 'document',
        )
        .map((entry) => '${_label(entry.key)}: ${entry.value}')
        .join('\n');
    return Card(
      child: ListTile(
        leading: const Icon(Icons.person_outline),
        title: Text(recipient ?? 'Shared user'),
        subtitle: details.isEmpty ? null : Text(details),
      ),
    );
  }

  Widget _attachmentTile(Map<String, dynamic> attachment) {
    final name =
        _firstText(attachment, const [
          'fileName',
          'docName',
          'documentName',
          'attachedFileName',
          'originalFileName',
          'originalName',
          'name',
        ]) ??
        'Attached file';
    final path = _firstText(attachment, const [
      'path',
      'filePath',
      'documentPath',
    ]);
    final isLoading = path != null && _loadingAttachments.contains(path);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.insert_drive_file_outlined),
        title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: path == null ? const Text('File path is unavailable.') : null,
        trailing: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.visibility_outlined),
        onTap: path == null || isLoading
            ? null
            : () => _viewAttachment(name: name, path: path),
      ),
    );
  }

  Future<void> _viewAttachment({
    required String name,
    required String path,
  }) async {
    setState(() => _loadingAttachments.add(path));
    try {
      final bytes = await widget.apiService.getDocumentAttachment(
        user: widget.user,
        filePath: path,
      );
      if (!mounted) return;
      if (!isImageAttachment(name)) {
        final result = await openAttachmentFile(
          name: name,
          bytes: bytes,
          mimeType: attachmentMimeType(name),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result == AttachmentOpenResult.opened
                  ? 'Opened "$name" in a compatible app.'
                  : 'Downloaded "$name". Open it with a compatible app.',
            ),
          ),
        );
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(name),
          content: SingleChildScrollView(
            child: Image.memory(
              bytes,
              errorBuilder: (_, _, _) =>
                  const Text('Could not display this attachment.'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } on AttachmentOpenException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _loadingAttachments.remove(path));
    }
  }

  String? _firstText(Map<String, dynamic> values, Iterable<String> keys) {
    for (final key in keys) {
      final value = values[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return null;
  }

  String _label(String key) {
    final spaced = key.replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (match) => '${match[1]} ${match[2]}',
    );
    return '${spaced[0].toUpperCase()}${spaced.substring(1)}';
  }
}
