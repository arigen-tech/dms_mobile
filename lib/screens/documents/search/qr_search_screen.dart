import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';

import '../../../core/constants/app_colors.dart';
import '../../../models/dashboard_model.dart';
import '../../../models/pending_document_detail.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../services/attachment_opener.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/page_header.dart';
import '../../settings/notification_screen.dart';
import 'qr_code_decoder.dart';

class QrSearchScreen extends StatefulWidget {
  const QrSearchScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<QrSearchScreen> createState() => _QrSearchScreenState();
}

class _QrSearchScreenState extends State<QrSearchScreen> {
  final _fileSearchController = TextEditingController();
  late final ApiService _apiService;
  late final bool _ownsApiService;
  PendingDocumentDetail? _document;
  List<AppNotification> _notifications = const [];
  UserModel? _activeUser;
  String? _error;
  String? _accountError;
  String? _readWarning;
  bool _isLookingUp = false;
  bool _isPickingImage = false;
  bool _isMarkingRead = false;
  Uint8List? _lastQrImageBytes;
  String? _lastQrImageName;
  final Set<String> _loadingFiles = {};

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _refreshAccountContext();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    _fileSearchController.dispose();
    super.dispose();
  }

  Future<void> _refreshAccountContext() async {
    try {
      final activeUser = await _apiService.getActiveRole(user: widget.user);
      final results = await Future.wait<Object>([
        _apiService.getDashboardCounts(user: activeUser),
        _apiService.getNotifications(user: activeUser),
        _apiService.getEmployeeProfile(user: activeUser),
      ]);
      if (!mounted) return;
      setState(() {
        _activeUser = activeUser;
        _notifications = results[1] as List<AppNotification>;
      });
    } on UnsupportedError catch (error) {
      if (mounted) {
        setState(
          () => _error = 'QR image scanning is not supported here: $error',
        );
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _accountError = error.message);
    }
  }

  Future<void> _pickQrImage() async {
    setState(() {
      _isPickingImage = true;
      _error = null;
    });
    try {
      final selection = await FilePicker.pickFile(type: FileType.image);
      if (selection == null || !mounted) return;
      final bytes = await selection.readAsBytes();
      if (bytes.isEmpty) {
        setState(() => _error = 'Could not read the selected QR image.');
        return;
      }
      final value = decodeQrCodeImage(bytes);
      if (value == null || value.trim().isEmpty) {
        setState(() => _error = 'No QR code was found in that image.');
      } else {
        await _searchCode(
          value,
          qrImageBytes: bytes,
          qrImageName: selection.name,
        );
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not scan that QR image: $error');
      }
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _openCamera() async {
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      _showMessage(
        'Live camera scanning is unavailable on this desktop build. Upload a QR image instead.',
      );
      return;
    }
    final result = await Navigator.of(context)
        .push<({String value, Uint8List? imageBytes})>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => const _QrCameraScreen(),
          ),
        );
    if (result != null && mounted) {
      await _searchCode(
        result.value,
        qrImageBytes: result.imageBytes,
        qrImageName: result.imageBytes == null ? null : 'camera-qr.jpg',
      );
    }
  }

  Future<void> _searchCode(
    String value, {
    Uint8List? qrImageBytes,
    String? qrImageName,
  }) async {
    setState(() {
      _isLookingUp = true;
      _document = null;
      _error = null;
      _readWarning = null;
      _lastQrImageBytes = qrImageBytes;
      _lastQrImageName = qrImageName;
    });
    String? readWarning;
    try {
      String? id;
      if (qrImageBytes != null && qrImageName != null) {
        try {
          final qrResponse = await _apiService.readQrCode(
            user: widget.user,
            fileName: qrImageName,
            bytes: qrImageBytes,
          );
          id = resolveQrDocumentId(value, serverResponse: qrResponse);
        } on ApiException catch (error) {
          readWarning = error.message;
        }
      }
      id ??= resolveQrDocumentId(value);
      if (id == null) {
        throw const ApiException(
          'The QR code did not provide a valid document ID.',
        );
      }
      final document = await _apiService.findDocumentById(
        user: widget.user,
        documentId: id,
      );
      if (!mounted) return;
      setState(() {
        _document = document;
        _readWarning = readWarning;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _readWarning = readWarning;
        });
      }
    } finally {
      if (mounted) setState(() => _isLookingUp = false);
    }
  }

  void _scanAnother() {
    setState(() {
      _document = null;
      _error = null;
      _readWarning = null;
      _lastQrImageBytes = null;
      _lastQrImageName = null;
      _fileSearchController.clear();
    });
  }

  Future<void> _retryMarkDocumentRead() async {
    final bytes = _lastQrImageBytes;
    final fileName = _lastQrImageName;
    if (bytes == null || fileName == null || _isMarkingRead) return;
    setState(() => _isMarkingRead = true);
    try {
      await _apiService.readQrCode(
        user: widget.user,
        fileName: fileName,
        bytes: bytes,
      );
      if (!mounted) return;
      setState(() => _readWarning = null);
      _showMessage('QR code processed successfully.');
    } on ApiException catch (error) {
      if (mounted) setState(() => _readWarning = error.message);
    } finally {
      if (mounted) setState(() => _isMarkingRead = false);
    }
  }

  int get _unreadNotificationCount =>
      _notifications.where((notification) => !notification.isRead).length;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'QR Search',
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
      ],
    ),
    body: LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const PageHeader(
            title: 'QR document search',
            subtitle:
                'Scan from the camera or upload a QR image to retrieve a document.',
            icon: Icons.qr_code_scanner_rounded,
          ),
          if (_accountError != null) ...[
            const SizedBox(height: 12),
            MaterialBanner(
              content: Text(
                'Could not refresh account information: $_accountError',
              ),
              actions: [
                TextButton(
                  onPressed: _refreshAccountContext,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (_document == null) _scanCard(constraints.maxWidth),
          if (_isLookingUp || _isPickingImage) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            _messageCard(_error!, isError: true),
          ],
          if (_document != null) ...[
            const SizedBox(height: 16),
            _documentCard(constraints.maxWidth),
          ],
        ],
      ),
    ),
  );

  Widget _scanCard(double availableWidth) {
    final wide = availableWidth >= 560;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Scan QR Code',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            if (wide)
              Row(
                children: [
                  Expanded(child: _scanOption(isUpload: true)),
                  const SizedBox(width: 14),
                  Expanded(child: _scanOption(isUpload: false)),
                ],
              )
            else ...[
              _scanOption(isUpload: true),
              const SizedBox(height: 14),
              _scanOption(isUpload: false),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scanOption({required bool isUpload}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Column(
      children: [
        Container(
          height: 150,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.accent.withValues(alpha: 0.3),
              width: 2,
            ),
          ),
          child: Icon(
            isUpload ? Icons.qr_code_2 : Icons.videocam_outlined,
            size: 52,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
          onPressed: _isLookingUp || _isPickingImage
              ? null
              : isUpload
              ? _pickQrImage
              : _openCamera,
          icon: Icon(
            isUpload ? Icons.upload_outlined : Icons.videocam_outlined,
          ),
          label: Text(isUpload ? 'Upload QR Code' : 'Open Camera'),
        ),
      ],
    ),
  );

  Widget _documentCard(double availableWidth) {
    final document = _document!;
    final attachments = document.attachments
        .where((attachment) {
          final query = _fileSearchController.text.trim().toLowerCase();
          return query.isEmpty ||
              _attachmentName(attachment).toLowerCase().contains(query);
        })
        .toList(growable: false);
    final fields = <(String, String)>[
      ('File No.', _value(document.fileNumber)),
      if (document.subject?.trim().isNotEmpty == true)
        ('Subject', document.subject!.trim()),
      if (document.category?.trim().isNotEmpty == true)
        ('Category', document.category!.trim()),
      ('Uploaded Date', _formatMetadataDate(document.uploadedDate)),
      ('Uploaded By', _value(document.uploadedBy)),
      ('Department', _value(document.department)),
      ('Branch', _value(document.branch)),
    ];

    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    Icons.description_outlined,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Document found',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _value(document.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                OutlinedButton.icon(
                  onPressed: _isLookingUp ? null : _scanAnother,
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: const Text('Scan again'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
            if (_readWarning != null) ...[
              const SizedBox(height: 12),
              _readWarningCard(),
            ],
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900
                    ? 4
                    : constraints.maxWidth >= 600
                    ? 3
                    : 2;
                const spacing = 8.0;
                final tileWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final (label, value) in fields)
                      SizedBox(
                        width: tileWidth,
                        child: _metadataTile(label, value),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Attached Files',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (attachments.isNotEmpty)
                  SizedBox(
                    width: availableWidth >= 700 ? 240 : 170,
                    child: TextField(
                      controller: _fileSearchController,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'Search files...',
                        prefixIcon: Icon(Icons.search, size: 18),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (attachments.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('No attached files found.'),
              )
            else if (availableWidth < 640)
              ...attachments.map(_attachmentCard)
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStatePropertyAll(
                    Theme.of(context).colorScheme.primaryContainer,
                  ),
                  columns: const [
                    DataColumn(label: Text('FILE NAME')),
                    DataColumn(label: Text('YEAR')),
                    DataColumn(label: Text('VERSION')),
                    DataColumn(label: Text('APPROVED BY')),
                    DataColumn(label: Text('ACTIONS')),
                  ],
                  rows: [
                    for (final attachment in attachments)
                      DataRow(
                        cells: [
                          DataCell(
                            SizedBox(
                              width: 180,
                              child: Text(
                                _attachmentName(attachment),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              _attachmentValue(attachment, const [
                                'year',
                                'financialYear',
                                'documentYear',
                              ]),
                            ),
                          ),
                          DataCell(
                            Text(
                              _attachmentValue(attachment, const [
                                'version',
                                'versionName',
                                'versionNo',
                                'versionNumber',
                              ]),
                            ),
                          ),
                          DataCell(
                            Text(
                              _attachmentValue(attachment, const [
                                'approvedBy',
                                'approvedByName',
                                'approvedByEmail',
                                'approver',
                              ]),
                            ),
                          ),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _fileAction(attachment, isDownload: false),
                                const SizedBox(width: 6),
                                _fileAction(attachment, isDownload: true),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _metadataTile(String label, String value) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 5),
          Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    ),
  );

  Widget _attachmentCard(Map<String, dynamic> attachment) {
    final name = _attachmentName(attachment);
    final year = _attachmentValue(attachment, const [
      'year',
      'financialYear',
      'documentYear',
    ]);
    final version = _attachmentValue(attachment, const [
      'version',
      'versionName',
      'versionNo',
      'versionNumber',
    ]);
    final approvedBy = _attachmentValue(attachment, const [
      'approvedBy',
      'approvedByName',
      'approvedByEmail',
      'approver',
    ]);
    final info = [
      if (year != '—') year,
      if (version != '—') 'Version $version',
      if (approvedBy != '—') 'Approved by $approvedBy',
    ].join(' • ');
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      key: ValueKey(
        'qr-attachment-${_attachmentValue(attachment, const ['id'])}',
      ),
      margin: const EdgeInsets.only(bottom: 8),
      color: colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    _attachmentIcon(name),
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (info.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          info,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _fileAction(attachment, isDownload: false)),
                const SizedBox(width: 8),
                Expanded(child: _fileAction(attachment, isDownload: true)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _readWarningCard() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: colors.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Document opened, but its read status was not updated.',
                  style: TextStyle(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _readWarning!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: _isMarkingRead ? null : _retryMarkDocumentRead,
            child: _isMarkingRead
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Retry'),
          ),
        ],
      ),
    );
  }

  IconData _attachmentIcon(String name) {
    final extension = name.split('.').last.toLowerCase();
    return switch (extension) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'xls' || 'xlsx' || 'csv' => Icons.table_chart_outlined,
      'png' || 'jpg' || 'jpeg' || 'webp' => Icons.image_outlined,
      'doc' || 'docx' => Icons.description_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  String _formatMetadataDate(String? value) {
    if (value == null || value.trim().isEmpty) return '—';
    final raw = value.trim();
    final numericDate = int.tryParse(raw);
    final parsed = numericDate == null
        ? DateTime.tryParse(raw)
        : DateTime.fromMillisecondsSinceEpoch(
            raw.length <= 10 ? numericDate * 1000 : numericDate,
          );
    if (parsed == null) return raw;
    return MaterialLocalizations.of(context).formatMediumDate(parsed.toLocal());
  }

  Widget _fileAction(
    Map<String, dynamic> attachment, {
    required bool isDownload,
  }) {
    final path = _attachmentValue(attachment, const [
      'path',
      'filePath',
      'documentPath',
    ]);
    final isLoading = _loadingFiles.contains(path);
    return OutlinedButton.icon(
      onPressed: path == '—' || isLoading
          ? null
          : () =>
                _openAttachment(attachment, path: path, isDownload: isDownload),
      icon: isLoading
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              isDownload ? Icons.download_outlined : Icons.visibility_outlined,
              size: 16,
            ),
      label: Text(isDownload ? 'Download' : 'View'),
    );
  }

  Future<void> _openAttachment(
    Map<String, dynamic> attachment, {
    required String path,
    required bool isDownload,
  }) async {
    setState(() => _loadingFiles.add(path));
    final name = _attachmentName(attachment);
    try {
      final bytes = await _apiService.getDocumentAttachment(
        user: widget.user,
        filePath: path,
        action: isDownload ? 'download' : 'view',
      );
      if (!mounted) return;
      if (isDownload) {
        await openAttachmentFile(
          name: name,
          bytes: bytes,
          mimeType: attachmentMimeType(name),
        );
      } else if (isImageAttachment(name)) {
        await _showImage(name, bytes);
      } else if (name.toLowerCase().endsWith('.pdf')) {
        await _showPdf(name, bytes);
      } else {
        await openAttachmentFile(
          name: name,
          bytes: bytes,
          mimeType: attachmentMimeType(name),
        );
      }
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } on AttachmentOpenException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _loadingFiles.remove(path));
    }
  }

  Future<void> _showImage(String name, Uint8List bytes) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(name),
      content: SingleChildScrollView(child: Image.memory(bytes)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  Future<void> _showPdf(String name, Uint8List bytes) => showDialog<void>(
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

  Widget _messageCard(String message, {required bool isError}) => Card(
    color: isError
        ? Theme.of(context).colorScheme.errorContainer
        : Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Padding(padding: const EdgeInsets.all(14), child: Text(message)),
  );

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _attachmentName(Map<String, dynamic> attachment) {
    final name = _firstText(attachment, const [
      'fileName',
      'docName',
      'originalFileName',
      'originalName',
      'documentName',
      'name',
    ]);
    if (name != null) return name.split(RegExp(r'[/\\]')).last;
    final path = _firstText(attachment, const [
      'path',
      'filePath',
      'documentPath',
    ]);
    return path?.split('/').last ?? 'Attached file';
  }

  String _attachmentValue(Map<String, dynamic> values, Iterable<String> keys) =>
      _firstText(values, keys) ?? '—';

  String? _firstText(Map<String, dynamic> values, Iterable<String> keys) {
    for (final key in keys) {
      final value = values[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return null;
  }

  String _value(String? value) =>
      value == null || value.trim().isEmpty ? '—' : value.trim();
}

class _QrCameraScreen extends StatefulWidget {
  const _QrCameraScreen();

  @override
  State<_QrCameraScreen> createState() => _QrCameraScreenState();
}

class _QrCameraScreenState extends State<_QrCameraScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
    returnImage: true,
  );
  bool _hasReturnedCode = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: DmsAppBar(
      title: 'Scan QR Code',
      leading: IconButton(
        tooltip: 'Close scanner',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
      ),
    ),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _controller,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Camera could not start: $error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          onDetect: (capture) {
            if (_hasReturnedCode) return;
            final value = capture.barcodes
                .map((barcode) => barcode.rawValue?.trim())
                .whereType<String>()
                .where((value) => value.isNotEmpty)
                .firstOrNull;
            if (value == null) return;
            _hasReturnedCode = true;
            Navigator.of(
              context,
            ).pop((value: value, imageBytes: capture.image));
          },
        ),
        Center(
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
        const Positioned(
          left: 24,
          right: 24,
          bottom: 36,
          child: Text(
            'Align the QR code inside the frame.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
