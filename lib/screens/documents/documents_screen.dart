import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/navigation_group_card.dart';
import '../../widgets/common/page_header.dart';
import 'approved/approved_documents_screen.dart';
import 'compare/compare_documents_screen.dart';
import 'duplicate/duplicate_documents_screen.dart';
import 'pending/pending_documents_screen.dart';
import 'rejected/rejected_documents_screen.dart';
import 'search/document_search_screen.dart';
import 'search/ocr_search_screen.dart';
import 'search/qr_search_screen.dart';
import 'shared/shared_documents_screen.dart';
import 'trash/trash_documents_screen.dart';
import 'upload_documents_screen.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
    this.allowedMenuUrls,
  });

  final UserModel user;
  final ApiService? apiService;
  final Set<String>? allowedMenuUrls;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  bool _allows(String url) =>
      widget.user.role == UserRole.user ||
      url == '/search' ||
      (url == '/bradminocr' &&
          (widget.user.role == UserRole.systemAdmin ||
              widget.user.role == UserRole.departmentAdmin)) ||
      widget.allowedMenuUrls == null ||
      widget.allowedMenuUrls!.contains(url.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final shortcuts = <(String, String, IconData, Widget)>[
      (
        '/shared-with-me',
        'Shared To You',
        Icons.folder_shared_outlined,
        SharedDocumentsScreen(user: widget.user, apiService: _apiService),
      ),
      widget.user.role == UserRole.user
          ? (
              '/upload-documents',
              'Upload',
              Icons.upload_file,
              UploadDocumentsScreen(user: widget.user, apiService: _apiService),
            )
          : (
              '/approve-documents',
              'Pending',
              Icons.pending_actions,
              PendingDocumentsScreen(
                user: widget.user,
                apiService: _apiService,
              ),
            ),
      (
        '/total-approved',
        'Approved',
        Icons.verified_outlined,
        ApprovedDocumentsScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/total-rejected',
        'Rejected',
        Icons.block_outlined,
        RejectedDocumentsScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/trash-documents',
        'Trash',
        Icons.delete_outline,
        TrashDocumentsScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/filecompare',
        'Compare',
        Icons.compare_arrows,
        CompareDocumentsScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/duplicate-files',
        'Duplicate File',
        Icons.file_copy_outlined,
        DuplicateDocumentsScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/search',
        'Search',
        Icons.search,
        DocumentSearchScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/searchbyscan',
        'QR Search',
        Icons.qr_code_scanner,
        QrSearchScreen(user: widget.user, apiService: _apiService),
      ),
      (
        '/bradminocr',
        'OCR Search',
        Icons.document_scanner_outlined,
        OcrSearchScreen(user: widget.user, apiService: _apiService),
      ),
    ];
    final visibleShortcuts = shortcuts
        .where((shortcut) => _allows(shortcut.$1))
        .toList(growable: false);
    final documentItems = visibleShortcuts
        .where(
          (shortcut) => !const {
            '/search',
            '/searchbyscan',
            '/bradminocr',
            '/shared-with-me',
            '/upload-documents',
          }.contains(shortcut.$1),
        )
        .toList(growable: false);
    final searchItems = visibleShortcuts
        .where(
          (shortcut) =>
              shortcut.$1 == '/search' ||
              shortcut.$1 == '/searchbyscan' ||
              shortcut.$1 == '/bradminocr',
        )
        .toList(growable: false);
    final otherItems = visibleShortcuts
        .where(
          (shortcut) =>
              shortcut.$1 == '/shared-with-me' || shortcut.$2 == 'Upload',
        )
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const PageHeader(
          title: 'Documents',
          subtitle: 'Choose a document task to continue.',
          icon: Icons.folder_open_outlined,
        ),
        const SizedBox(height: 16),
        if (documentItems.isNotEmpty)
          _groupCard(
            context,
            keyName: 'documents',
            title: 'Document',
            icon: Icons.folder_copy_outlined,
            items: documentItems,
          ),
        if (searchItems.isNotEmpty)
          _groupCard(
            context,
            keyName: 'ocr-search',
            title: 'OCR & Search',
            icon: Icons.document_scanner_outlined,
            items: searchItems,
          ),
        if (otherItems.isNotEmpty)
          _groupCard(
            context,
            keyName: 'other',
            title: 'More',
            icon: Icons.more_horiz,
            items: otherItems,
          ),
      ],
    );
  }

  Widget _groupCard(
    BuildContext context, {
    required String keyName,
    required String title,
    required IconData icon,
    required List<(String, String, IconData, Widget)> items,
  }) => NavigationGroupCard(
    key: ValueKey('documents-group-$keyName'),
    title: title,
    icon: icon,
    items: [
      for (var index = 0; index < items.length; index++)
        NavigationGroupItem(
          key: ValueKey('documents-item-$keyName-$index'),
          title: items[index].$2,
          icon: items[index].$3,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => items[index].$4)),
        ),
    ],
  );
}
