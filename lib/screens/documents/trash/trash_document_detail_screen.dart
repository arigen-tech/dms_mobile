import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../services/attachment_opener.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/document_detail_content.dart';

class TrashDocumentDetailScreen extends StatefulWidget {
  const TrashDocumentDetailScreen({
    super.key,
    required this.user,
    required this.document,
    required this.documentHeaderId,
    required this.documentDetailId,
    required this.apiService,
  });

  final UserModel user;
  final DocumentModel document;
  final String documentHeaderId;
  final String documentDetailId;
  final ApiService apiService;

  @override
  State<TrashDocumentDetailScreen> createState() =>
      _TrashDocumentDetailScreenState();
}

class _TrashDocumentDetailScreenState extends State<TrashDocumentDetailScreen> {
  Uint8List? _qrCode;
  String? _qrError;
  bool _isQrLoading = true;
  bool _isRestoring = false;
  final Set<String> _loadingAttachments = {};

  @override
  void initState() {
    super.initState();
    _loadQrCode();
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
      title: widget.document.title,
      actions: [
        IconButton(
          tooltip: 'Retry QR code',
          onPressed: _isQrLoading ? null : _loadQrCode,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: DocumentDetailContent(
      title: widget.document.title,
      fileNumber: widget.document.id,
      subtitle: 'Archived document information and available attachments.',
      icon: Icons.delete_outline,
      statusLabel: 'Trash',
      statusColor: AppColors.trash,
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
      qrContent: _qrCodeContent(),
      attachments: widget.document.attachments
          .map(_attachmentTile)
          .toList(growable: false),
      afterAttachments: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const ValueKey('trash-detail-restore'),
            onPressed: _isRestoring ? null : _restoreDocument,
            icon: _isRestoring
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.restore),
            label: const Text('Restore document'),
          ),
        ),
      ],
    ),
  );

  Future<void> _restoreDocument() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore document?'),
        content: Text(
          'Restore "${widget.document.title}" from trash? '
          'It will be removed from the Trash list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-restore-document'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore document'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isRestoring = true);
    try {
      await widget.apiService.setDocumentTrashStatus(
        user: widget.user,
        documentDetailId: widget.documentDetailId,
        isDeleted: false,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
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
