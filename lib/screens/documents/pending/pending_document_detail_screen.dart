import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/document_model.dart';
import '../../../models/pending_document_detail.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../services/attachment_opener.dart';
import '../document_browser.dart';
import '../../../widgets/common/centered_feedback.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/page_header.dart';

class PendingDocumentDetailScreen extends StatefulWidget {
  const PendingDocumentDetailScreen({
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
  State<PendingDocumentDetailScreen> createState() =>
      _PendingDocumentDetailScreenState();
}

class _PendingDocumentDetailScreenState
    extends State<PendingDocumentDetailScreen> {
  PendingDocumentDetail? _details;
  String? _error;
  String? _qrError;
  Uint8List? _qrCodeBytes;
  final Map<String, String> _attachmentStatuses = {};
  final Set<String> _updatingAttachmentIds = {};
  final Set<String> _viewingAttachments = {};
  bool _isLoading = true;
  bool _isQrLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _refresh() => _loadDetails();

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final details = await widget.apiService.getPendingDocumentDetails(
        user: widget.user,
        documentHeaderId: widget.documentHeaderId,
      );
      if (!mounted) return;
      setState(() {
        _details = details;
        _attachmentStatuses
          ..clear()
          ..addEntries(
            details.attachments.map((attachment) {
              final id = _attachmentText(attachment, const ['id']);
              final status =
                  _attachmentText(attachment, const ['status']) ?? 'PENDING';
              return id == null ? null : MapEntry(id, status);
            }).whereType<MapEntry<String, String>>(),
          );
        _isLoading = false;
      });
      await _loadQrCode(details.qrCode);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadQrCode([String? embeddedQrCode]) async {
    setState(() {
      _isQrLoading = true;
      _qrError = null;
    });
    final embeddedBytes = _decodeEmbeddedQrCode(embeddedQrCode);
    if (embeddedBytes != null) {
      if (!mounted) return;
      setState(() {
        _qrCodeBytes = embeddedBytes;
        _isQrLoading = false;
      });
      return;
    }
    try {
      final bytes = await widget.apiService.getPendingDocumentQrCode(
        user: widget.user,
        documentHeaderId: widget.documentHeaderId,
      );
      if (!mounted) return;
      setState(() {
        _qrCodeBytes = bytes;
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

  Uint8List? _decodeEmbeddedQrCode(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    var encoded = value.trim();
    final dataUri = RegExp(
      r'^data:image\/png;base64,(.*)$',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(encoded);
    if (dataUri != null) {
      encoded = dataUri.group(1)!;
    } else if (encoded.startsWith('data:')) {
      return null;
    }
    try {
      final bytes = Uint8List.fromList(base64.decode(encoded));
      if (bytes.length >= 8 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4e &&
          bytes[3] == 0x47 &&
          bytes[4] == 0x0d &&
          bytes[5] == 0x0a &&
          bytes[6] == 0x1a &&
          bytes[7] == 0x0a) {
        return bytes;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'Document details',
      actions: [
        IconButton(
          tooltip: 'Refresh document details',
          onPressed: _isLoading || _isQrLoading ? null : _refresh,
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
                  const Icon(
                    Icons.cloud_off_outlined,
                    size: 44,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: 12),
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
    final metadata = <Widget>[
      _detailField(
        context,
        'Branch',
        details.branch ?? widget.user.branchName,
        Icons.account_tree_outlined,
      ),
      _detailField(
        context,
        'Department',
        details.department ?? widget.document.department,
        Icons.business_outlined,
      ),
      _detailField(context, 'File No.', fileNumber, Icons.tag_outlined),
      _detailField(
        context,
        'Uploaded Date',
        _formatUploadedDate(details.uploadedDate),
        Icons.calendar_today_outlined,
      ),
      _detailField(
        context,
        'Uploaded By',
        _displayUploader(details.uploadedBy, widget.document.owner),
        Icons.person_outline,
      ),
      if (_hasValue(details.subject ?? widget.document.subject))
        _detailField(
          context,
          'Subject',
          details.subject ?? widget.document.subject,
          Icons.subject_outlined,
        ),
      if (_hasValue(details.category ?? widget.document.category))
        _detailField(
          context,
          'Category',
          details.category ?? widget.document.category,
          Icons.category_outlined,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        PageHeader(
          title: title,
          subtitle: 'Review document information and take an approval action.',
          icon: Icons.pending_actions_outlined,
          trailing: CountBadge(
            label: 'FILES',
            value: '${widget.document.attachmentCount}',
            color: AppColors.pending,
          ),
        ),
        const SizedBox(height: 14),
        _documentHeader(context, title, fileNumber),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Document information',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 640 ? 3 : 2;
                    final gap = 10.0;
                    final itemWidth =
                        (constraints.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: metadata
                          .map(
                            (field) => SizedBox(width: itemWidth, child: field),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _qrSection(context),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Attached Files',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${details.attachments.length}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (details.attachments.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: const ListTile(
              minTileHeight: 72,
              leading: Icon(Icons.folder_open_outlined),
              title: Text('No attached files'),
            ),
          )
        else
          ...details.attachments.map(_attachmentTile),
      ],
    );
  }

  Widget _documentHeader(
    BuildContext context,
    String title,
    String fileNumber,
  ) {
    final statusColor = _statusColor(widget.document.status);
    return Semantics(
      container: true,
      label:
          '$title, file number $fileNumber, '
          '${_statusLabel(widget.document.status)}',
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.primaryDark, AppColors.primary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Icon(
                Icons.description_outlined,
                color: Colors.white,
                size: 27,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'File No. $fileNumber',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _statusLabel(widget.document.status),
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailField(
    BuildContext context,
    String label,
    String? value,
    IconData icon,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayValue = _hasValue(value) ? value!.trim() : '—';
    return Semantics(
      container: true,
      label: '$label: $displayValue',
      child: Container(
        constraints: const BoxConstraints(minHeight: 82),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              displayValue,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _qrSection(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: const ValueKey('document-qr-section'),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.qr_code_2_rounded,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ),
        title: Text(
          'QR Code',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text('Scan to identify this document'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Center(child: _qrCode()),
          ),
        ],
      ),
    ),
  );

  String? _formatUploadedDate(String? value) {
    if (value == null || value.trim().isEmpty) return value;
    final trimmed = value.trim();
    final numericDate = int.tryParse(trimmed);
    final parsed = numericDate == null
        ? DateTime.tryParse(trimmed)
        : DateTime.fromMillisecondsSinceEpoch(
            trimmed.length <= 10 ? numericDate * 1000 : numericDate,
          );
    if (parsed == null) return value;
    final date = parsed.toLocal();
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  bool _hasValue(String? value) => value?.trim().isNotEmpty == true;

  Color _statusColor(DocumentStatus status) => switch (status) {
    DocumentStatus.pending => AppColors.pending,
    DocumentStatus.approved => AppColors.approved,
    DocumentStatus.rejected => AppColors.rejected,
    DocumentStatus.trash => AppColors.trash,
    DocumentStatus.shared => AppColors.accent,
  };

  String _statusLabel(DocumentStatus status) => switch (status) {
    DocumentStatus.pending => 'Pending review',
    DocumentStatus.approved => 'Approved',
    DocumentStatus.rejected => 'Rejected',
    DocumentStatus.trash => 'Trash',
    DocumentStatus.shared => 'Shared',
  };

  String _displayUploader(String? detailUploader, String fallback) {
    if (detailUploader == null || detailUploader.trim().isEmpty) {
      return fallback;
    }
    if (detailUploader.contains('@') && fallback.isNotEmpty) return fallback;
    return detailUploader;
  }

  Widget _qrCode() {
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
            onPressed: () => _loadQrCode(_details?.qrCode),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry QR code'),
          ),
        ],
      );
    }
    return Image.memory(
      _qrCodeBytes!,
      width: 144,
      height: 144,
      errorBuilder: (_, _, _) => const Text('Could not display QR code image.'),
    );
  }

  Widget _attachmentTile(Map<String, dynamic> attachment) {
    final id = _attachmentText(attachment, const ['id']);
    final path = _attachmentPath(attachment);
    final name =
        _attachmentText(attachment, [
          'fileName',
          'docName',
          'documentName',
          'attachedFileName',
          'documentFileName',
          'originalFileName',
          'originalName',
          'name',
        ]) ??
        path?.split('/').last ??
        'Attached file';
    final parsedName = parseFileName(name);
    final year =
        _attachmentText(attachment, const [
          'year',
          'fileYear',
          'documentYear',
        ]) ??
        parsedName.year ??
        _pathYear(path);
    final version =
        _attachmentText(attachment, const [
          'version',
          'versionNo',
          'versionNumber',
          'documentVersion',
        ]) ??
        parsedName.version ??
        _pathVersion(path);
    final status =
        _attachmentStatuses[id] ??
        _attachmentText(attachment, const [
          'status',
          'documentStatus',
          'fileStatus',
        ]);
    final statusColor = _attachmentStatusColor(status);
    final extension = name.contains('.') ? name.split('.').last : '';
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              minLeadingWidth: 48,
              leading: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  _attachmentIcon(extension),
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
              title: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              subtitle: year == null && version == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (year != null)
                            _attachmentMetadataChip(colorScheme, 'Year: $year'),
                          if (version != null)
                            _attachmentMetadataChip(
                              colorScheme,
                              'Version: $version',
                            ),
                        ],
                      ),
                    ),
              trailing: status == null
                  ? null
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
            ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: ValueKey('view-attachment-${id ?? name}'),
                onPressed: path == null || _viewingAttachments.contains(path)
                    ? null
                    : () => _viewAttachment(name: name, path: path),
                icon: _viewingAttachments.contains(path)
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.visibility_outlined),
                label: Text(
                  path == null ? 'File path unavailable' : 'View attachment',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (id != null &&
                (_attachmentStatuses[id] ?? 'PENDING').toUpperCase() ==
                    'PENDING') ...[
              const SizedBox(height: 8),
              if (_updatingAttachmentIds.contains(id))
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: LinearProgressIndicator(),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: ValueKey('reject-attachment-$id'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.rejected,
                          side: BorderSide(
                            color: AppColors.rejected.withValues(alpha: 0.5),
                          ),
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _updateAttachmentStatus(
                          id: id,
                          name: name,
                          status: 'REJECTED',
                        ),
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: ValueKey('accept-attachment-$id'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.approved,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _updateAttachmentStatus(
                          id: id,
                          name: name,
                          status: 'APPROVED',
                        ),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Accept'),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _attachmentMetadataChip(ColorScheme colorScheme, String label) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: colorScheme.secondaryContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: colorScheme.onSecondaryContainer,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  String? _attachmentPath(Map<String, dynamic> attachment) {
    final value = _attachmentText(attachment, const [
      'path',
      'filePath',
      'documentPath',
      'attachmentPath',
      'fileUrl',
      'documentUrl',
      'url',
    ]);
    if (value == null) return null;

    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) return value.replaceAll(r'\', '/');

    const downloadPath = '/Dms/api/documents/download/';
    final index = uri.path.indexOf(downloadPath);
    if (index >= 0) {
      return uri.path.substring(index + downloadPath.length);
    }

    return uri.path.replaceFirst(RegExp(r'^/'), '');
  }

  String? _pathYear(String? path) {
    if (path == null) return null;
    for (final part in path.split(RegExp(r'[/\\]'))) {
      if (RegExp(r'^\d{4}$').hasMatch(part)) return part;
    }
    return null;
  }

  String? _pathVersion(String? path) {
    if (path == null) return null;
    for (final part in path.split(RegExp(r'[/\\]'))) {
      if (RegExp(
            r'^(?:[a-z])?\d+(?:\.\d+)*$',
            caseSensitive: false,
          ).hasMatch(part) &&
          !RegExp(r'^\d{4}$').hasMatch(part)) {
        return part;
      }
    }
    return null;
  }

  Future<void> _viewAttachment({
    required String name,
    required String path,
  }) async {
    setState(() => _viewingAttachments.add(path));
    try {
      final bytes = await widget.apiService.getDocumentAttachment(
        user: widget.user,
        filePath: path,
        action: 'view',
      );
      if (!mounted) return;
      setState(() => _viewingAttachments.remove(path));

      if (isImageAttachment(name)) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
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
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      } else if (name.toLowerCase().endsWith('.pdf')) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => Scaffold(
            appBar: DmsAppBar(
              title: name,
              leading: IconButton(
                tooltip: 'Close preview',
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close),
              ),
            ),
            body: PdfPreview(
              build: (_) async => bytes,
              allowPrinting: false,
              allowSharing: false,
              canChangeOrientation: false,
              canChangePageFormat: false,
            ),
          ),
        );
      } else {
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
      }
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
      if (mounted) setState(() => _viewingAttachments.remove(path));
    }
  }

  Color _attachmentStatusColor(String? status) {
    final normalized = status?.toUpperCase();
    return switch (normalized) {
      'APPROVED' || 'ACCEPTED' => AppColors.approved,
      'REJECTED' => AppColors.rejected,
      _ => AppColors.pending,
    };
  }

  IconData _attachmentIcon(String extension) =>
      switch (extension.toLowerCase()) {
        'pdf' => Icons.picture_as_pdf_outlined,
        'xls' || 'xlsx' || 'csv' => Icons.table_chart_outlined,
        'png' || 'jpg' || 'jpeg' || 'webp' => Icons.image_outlined,
        'doc' || 'docx' => Icons.description_outlined,
        _ => Icons.insert_drive_file_outlined,
      };

  Future<void> _updateAttachmentStatus({
    required String id,
    required String name,
    required String status,
  }) async {
    final action = status == 'APPROVED' ? 'accept' : 'reject';
    String? rejectionReason;
    if (status == 'REJECTED') {
      rejectionReason = await _requestRejectionReason(name);
      if (rejectionReason == null || !mounted) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Accept file?'),
          content: Text('Are you sure you want to $action "$name"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Accept'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _updatingAttachmentIds.add(id));
    try {
      await widget.apiService.updateDocumentApprovalStatus(
        user: widget.user,
        documentId: id,
        status: status,
        rejectionReason: rejectionReason,
      );
      if (!mounted) return;
      setState(() => _attachmentStatuses[id] = status);
      showCenteredFeedback(
        context,
        message: 'File ${status == 'APPROVED' ? 'accepted' : 'rejected'}.',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showCenteredFeedback(context, message: error.message, isError: true);
    } finally {
      if (mounted) setState(() => _updatingAttachmentIds.remove(id));
    }
  }

  Future<String?> _requestRejectionReason(String name) {
    return showDialog<String>(
      context: context,
      builder: (_) => _RejectionReasonDialog(name: name),
    );
  }

  String? _attachmentText(
    Map<String, dynamic> attachment,
    Iterable<String> keys,
  ) {
    for (final key in keys) {
      final item = _attachmentValue(attachment, key);
      if (item is String || item is num) {
        final value = item.toString().trim();
        if (value.isNotEmpty) return value;
      }
      if (item is Map<String, dynamic>) {
        final name = item['name']?.toString().trim();
        if (name?.isNotEmpty == true) return name;
      }
    }
    return null;
  }

  dynamic _attachmentValue(Map<String, dynamic> attachment, String key) {
    final normalizedKey = key.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]'),
      '',
    );
    for (final entry in attachment.entries) {
      if (entry.key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') ==
          normalizedKey) {
        return entry.value;
      }
    }
    return null;
  }
}

class _RejectionReasonDialog extends StatefulWidget {
  const _RejectionReasonDialog({required this.name});

  final String name;

  @override
  State<_RejectionReasonDialog> createState() => _RejectionReasonDialogState();
}

class _RejectionReasonDialogState extends State<_RejectionReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reject file?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Enter a reason for rejecting "${widget.name}".'),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('rejection-reason'),
          controller: _controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Rejection reason',
            hintText: 'Enter reason',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Reject'),
      ),
    ],
  );
}
