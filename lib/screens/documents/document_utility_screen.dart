import 'package:flutter/material.dart';
import '../../models/document_model.dart';
import '../../widgets/common/dms_app_bar.dart';

enum DocumentUtility { search, qr, ocr, compare, duplicate }

class DocumentUtilityScreen extends StatefulWidget {
  const DocumentUtilityScreen({
    super.key,
    required this.title,
    required this.utility,
  });
  final String title;
  final DocumentUtility utility;

  @override
  State<DocumentUtilityScreen> createState() => _DocumentUtilityScreenState();
}

class _DocumentUtilityScreenState extends State<DocumentUtilityScreen> {
  final _queryController = TextEditingController();
  String? _first;
  String? _second;
  bool _searched = false;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final docs = DocumentModel.samples;
    return Scaffold(
      appBar: DmsAppBar(title: widget.title),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.utility == DocumentUtility.compare) ...[
            DropdownButtonFormField<String>(
              initialValue: _first,
              decoration: const InputDecoration(labelText: 'First document'),
              items: docs
                  .map(
                    (d) => DropdownMenuItem(value: d.id, child: Text(d.title)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _first = value),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _second,
              decoration: const InputDecoration(labelText: 'Second document'),
              items: docs
                  .map(
                    (d) => DropdownMenuItem(value: d.id, child: Text(d.title)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _second = value),
            ),
          ] else
            TextField(
              controller: _queryController,
              decoration: InputDecoration(
                labelText: switch (widget.utility) {
                  DocumentUtility.qr => 'QR code or document ID',
                  DocumentUtility.ocr => 'Text to find in scanned documents',
                  DocumentUtility.duplicate => 'File name or checksum',
                  _ => 'Search documents',
                },
                prefixIcon: Icon(switch (widget.utility) {
                  DocumentUtility.qr => Icons.qr_code_scanner,
                  DocumentUtility.ocr => Icons.document_scanner_outlined,
                  DocumentUtility.duplicate => Icons.file_copy_outlined,
                  _ => Icons.search,
                }),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => setState(() => _searched = true),
            icon: const Icon(Icons.search),
            label: Text(
              widget.utility == DocumentUtility.compare
                  ? 'Compare documents'
                  : 'Search',
            ),
          ),
          if (_searched) ...[
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  widget.utility == DocumentUtility.compare
                      ? _first == null || _second == null || _first == _second
                            ? 'Select two different documents to compare.'
                            : 'Comparison ready. Document metadata differs by file, owner, status, and update date.'
                      : 'No matching results yet. Connect the document search service to search your files.',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
