import 'package:flutter/material.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../models/document_model.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../approved/approved_document_detail_screen.dart';
import '../document_browser.dart';

class SharedDocumentsScreen extends StatefulWidget {
  const SharedDocumentsScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<SharedDocumentsScreen> createState() => _SharedDocumentsScreenState();
}

class _SharedDocumentsScreenState extends State<SharedDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  List<DocumentModel> _documents = const [];
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadDocuments();
  }

  @override
  void didUpdateWidget(covariant SharedDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadDocuments();
  }

  @override
  void dispose() {
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadDocuments() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final documents = await _apiService.getDocumentsSharedWithMe(user: user);
      if (!mounted || user != widget.user) return;
      setState(() {
        _documents = documents;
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
      title: 'Shared To You',
      actions: [
        IconButton(
          tooltip: 'Refresh shared documents',
          onPressed: _isLoading ? null : _loadDocuments,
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
                    onPressed: _loadDocuments,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : DocumentBrowserScreen(
            title: 'Shared To You',
            status: DocumentStatus.shared,
            documents: _documents,
            onViewDocument: _openDocument,
          ),
  );

  void _openDocument(DocumentModel document) {
    final headerId = document.headerId;
    if (headerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This document does not have a valid header ID.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApprovedDocumentDetailScreen(
          user: widget.user,
          document: document,
          documentHeaderId: headerId,
          apiService: _apiService,
        ),
      ),
    );
  }
}
