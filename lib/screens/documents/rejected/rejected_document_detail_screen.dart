import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/document_model.dart';
import '../../../models/pending_document_detail.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../services/attachment_opener.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/document_detail_content.dart';

class RejectedDocumentDetailScreen extends StatefulWidget {
  const RejectedDocumentDetailScreen({
    super.key,
    required this.user,
    required this.document,
    required this.documentHeaderId,
    required this.apiService,
    this.branchFallback,
  });

  final UserModel user;
  final DocumentModel document;
  final String documentHeaderId;
  final ApiService apiService;
  final String? branchFallback;

  @override
  State<RejectedDocumentDetailScreen> createState() =>
      _RejectedDocumentDetailScreenState();
}

class _RejectedDocumentDetailScreenState
    extends State<RejectedDocumentDetailScreen> {
  PendingDocumentDetail? _details;
  Uint8List? _qrCode;
  String? _error;
  String? _qrError;
  bool _isLoading = true;
  bool _isQrLoading = true;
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
    });
    try {
      final details = await widget.apiService.getRejectedDocumentDetails(
        user: widget.user,
        documentHeaderId: widget.documentHeaderId,
      );
      if (!mounted) return;
      setState(() {
        _details = details;
        _isLoading = false;
      });
      await _loadQrCode();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: _details?.title ?? widget.document.title,
      toolbarHeight: 72,
      titleMaxLines: 2,
      actions: [
        IconButton(
          tooltip: 'Refresh document details',
          onPressed: _isLoading || _isQrLoading ? null : _loadDetails,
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
                    onPressed: _loadDetails,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : _buildDetails(_details!),
  );

  Widget _buildDetails(PendingDocumentDetail details) {
    final title = details.title ?? widget.document.title;
    final fileNumber = details.fileNumber ?? widget.document.id;
    final fields = <DocumentDetailField>[
      DocumentDetailField(
        label: 'Branch',
        value:
            details.branch ?? widget.branchFallback ?? widget.user.branchName,
        icon: Icons.account_tree_outlined,
      ),
      DocumentDetailField(
        label: 'Department',
        value: details.department ?? widget.document.department,
        icon: Icons.business_outlined,
      ),
      DocumentDetailField(
        label: 'File No.',
        value: fileNumber,
        icon: Icons.tag_outlined,
      ),
      DocumentDetailField(
        label: 'Uploaded Date',
        value: formatDocumentDetailDate(details.uploadedDate),
        icon: Icons.calendar_today_outlined,
      ),
      DocumentDetailField(
        label: 'Uploaded By',
        value: details.uploadedBy ?? widget.document.owner,
        icon: Icons.person_outline,
      ),
    ];
    if (details.subject?.trim().isNotEmpty == true) {
      fields.add(
        DocumentDetailField(
          label: 'Subject',
          value: details.subject,
          icon: Icons.subject_outlined,
        ),
      );
    }
    if (details.category?.trim().isNotEmpty == true) {
      fields.add(
        DocumentDetailField(
          label: 'Category',
          value: details.category,
          icon: Icons.category_outlined,
        ),
      );
    }
    return DocumentDetailContent(
      title: title,
      fileNumber: fileNumber,
      subtitle: 'Review rejected document information and attachments.',
      icon: Icons.cancel_outlined,
      statusLabel: 'Rejected',
      statusColor: AppColors.rejected,
      fileCount: widget.document.attachmentCount,
      fields: fields,
      qrContent: _qrCodeContent(),
      attachments: details.attachments
          .map(_attachmentTile)
          .toList(growable: false),
    );
  }

  Widget _qrCodeContent() {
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
      errorBuilder: (_, _, _) => const Text('Could not display QR code image.'),
    );
  }

  Widget _attachmentTile(Map<String, dynamic> attachment) {
    final name =
        _attachmentText(attachment, const [
          'fileName',
          'docName',
          'documentName',
          'attachedFileName',
          'originalFileName',
          'originalName',
          'name',
        ]) ??
        'Attached file';
    final path = _attachmentText(attachment, const [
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

  String? _attachmentText(
    Map<String, dynamic> attachment,
    Iterable<String> keys,
  ) {
    for (final key in keys) {
      final normalizedKey = key.toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9]'),
        '',
      );
      for (final entry in attachment.entries) {
        if (entry.key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') !=
            normalizedKey) {
          continue;
        }
        final value = entry.value;
        if (value is String || value is num) {
          final text = value.toString().trim();
          if (text.isNotEmpty) return text;
        }
      }
    }
    return null;
  }
}
