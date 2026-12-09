import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/dashboard_model.dart';
import '../../models/document_model.dart';
import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/centered_feedback.dart';
import '../../widgets/common/dms_app_bar.dart';

class UploadDocumentsScreen extends StatefulWidget {
  const UploadDocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
    this.documentHeaderId,
  });

  final UserModel user;
  final ApiService? apiService;
  final String? documentHeaderId;

  @override
  State<UploadDocumentsScreen> createState() => _UploadDocumentsScreenState();
}

class _UploadDocumentsScreenState extends State<UploadDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;

  final _fileNoController = TextEditingController();
  final _titleController = TextEditingController();
  final _subjectController = TextEditingController();
  final _versionController = TextEditingController(text: '1.0.0');
  final List<_UploadMetadataEntry> _metadata = [_UploadMetadataEntry()];

  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _years = const [];
  List<DocumentModel> _pending = const [];
  List<PlatformFile> _files = const [];
  String? _categoryId;
  String? _year;
  String? _branchName;
  String? _departmentName;
  String? _editingHeaderId;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _editingHeaderId = widget.documentHeaderId;
    _load();
  }

  @override
  void dispose() {
    _fileNoController.dispose();
    _titleController.dispose();
    _subjectController.dispose();
    _versionController.dispose();
    for (final entry in _metadata) {
      entry.dispose();
    }
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final requests = <Future<dynamic>>[
        _apiService.getActiveRole(user: widget.user),
        _apiService.getActiveCategories(user: widget.user),
        _apiService.getActiveYears(user: widget.user),
        _apiService.getEmployeeProfile(user: widget.user),
        _apiService.getPendingDocuments(user: widget.user),
        _apiService.getNotifications(user: widget.user),
      ];
      if (widget.documentHeaderId != null) {
        requests
          ..add(_apiService.getDashboardCounts(user: widget.user))
          ..add(
            _apiService.getDocumentHeaderById(
              user: widget.user,
              documentHeaderId: widget.documentHeaderId!,
            ),
          );
      }
      final results = await Future.wait<dynamic>(requests);
      final activeUser = results[0] as UserModel;
      final categories = results[1] as List<Map<String, dynamic>>;
      final years = results[2] as List<Map<String, dynamic>>;
      final profile = results[3] as EmployeeProfile;
      final isBranchAdmin = activeUser.role == UserRole.branchAdmin;
      final employeeBranch = profile.branchName?.trim();
      if (isBranchAdmin && employeeBranch?.isNotEmpty != true) {
        throw const ApiException(
          'The employee profile must include a branch to upload documents.',
        );
      }
      final yearValues = years
          .map(
            (row) =>
                _value(row, const ['year', 'yearName', 'name', 'yearId', 'id']),
          )
          .whereType<String>()
          .toSet();
      final currentYear = DateTime.now().year.toString();
      final existingHeader = widget.documentHeaderId == null
          ? null
          : results[7] as Map<String, dynamic>;
      final existingDetailsList = existingHeader?['documentDetails'] is List
          ? (existingHeader!['documentDetails'] as List)
                .whereType<Map<String, dynamic>>()
                .toList()
          : const <Map<String, dynamic>>[];
      final existingDetails = existingDetailsList.isEmpty
          ? null
          : existingDetailsList.first;
      final existingYear =
          existingDetails?['year']?.toString() ??
          (existingDetails?['yearMaster'] is Map<String, dynamic>
              ? (existingDetails!['yearMaster'] as Map<String, dynamic>)['year']
                    ?.toString()
              : null);
      final existingYearId =
          existingDetails?['yearId']?.toString() ??
          (existingDetails?['yearMaster'] is Map<String, dynamic>
              ? (existingDetails!['yearMaster'] as Map<String, dynamic>)['id']
                    ?.toString()
              : null);
      final matchingYears = years
          .where((row) => _value(row, const ['yearId', 'id']) == existingYearId)
          .map(
            (row) =>
                _value(row, const ['year', 'yearName', 'name', 'yearId', 'id']),
          )
          .whereType<String>()
          .toList();
      final selectedExistingYear =
          existingYear != null && yearValues.contains(existingYear)
          ? existingYear
          : matchingYears.isEmpty
          ? null
          : matchingYears.first;
      final categoryMaster = existingHeader?['categoryMaster'];
      final branchMaster = existingHeader?['branchMaster'];
      final departmentMaster = existingHeader?['departmentMaster'];
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _years = years;
        _year =
            selectedExistingYear ??
            _year ??
            (yearValues.contains(currentYear)
                ? currentYear
                : yearValues.isEmpty
                ? null
                : yearValues.first);
        if (existingHeader != null) {
          _fileNoController.text = existingHeader['fileNo']?.toString() ?? '';
          _titleController.text = existingHeader['title']?.toString() ?? '';
          _subjectController.text = existingHeader['subject']?.toString() ?? '';
          _categoryId = categoryMaster is Map<String, dynamic>
              ? categoryMaster['id']?.toString()
              : null;
          final version = existingDetails?['version']?.toString();
          if (version != null && version.isNotEmpty) {
            _versionController.text = version;
          }
        }
        _branchName = isBranchAdmin
            ? employeeBranch
            : (branchMaster is Map<String, dynamic>
                      ? branchMaster['name']?.toString()
                      : null) ??
                  profile.branchName;
        _departmentName =
            (departmentMaster is Map<String, dynamic>
                ? departmentMaster['name']?.toString()
                : null) ??
            profile.departmentName;
        _pending = results[4] as List<DocumentModel>;
        _isLoading = false;
      });
      if (activeUser.id != widget.user.id) return;
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  String? _value(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
      if (value is Map<String, dynamic>) {
        final nested = _value(value, const ['id', 'name', 'year']);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.pickFiles();
    if (result.isEmpty) return;
    setState(() {
      _files = [..._files, ...result];
    });
  }

  Future<void> _save() async {
    final missingFields = <String>[
      if (_fileNoController.text.trim().isEmpty) 'file number',
      if (_titleController.text.trim().isEmpty) 'title',
      if (_subjectController.text.trim().isEmpty) 'subject',
      if (_categoryId == null) 'category',
      if (_year == null) 'year',
      if (_files.isEmpty) 'file',
    ];
    if (missingFields.isNotEmpty) {
      showCenteredFeedback(
        context,
        message: 'Please provide: ${missingFields.join(', ')}.',
        isError: true,
      );
      return;
    }
    final categoryName = _categories
        .where((row) => _value(row, const ['id', 'categoryId']) == _categoryId)
        .map((row) => _value(row, const ['categoryName', 'name']) ?? '')
        .firstWhere((name) => name.isNotEmpty, orElse: () => 'Category');
    Map<String, dynamic>? selectedYear;
    for (final row in _years) {
      if (_value(row, const ['year', 'yearName', 'name', 'yearId', 'id']) ==
          _year) {
        selectedYear = row;
        break;
      }
    }
    final yearId = selectedYear == null
        ? null
        : _value(selectedYear, const ['yearId', 'id']);
    if (yearId == null) {
      showCenteredFeedback(
        context,
        message: 'The selected year has no valid ID.',
        isError: true,
      );
      return;
    }
    final isUpdate = _editingHeaderId != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isUpdate ? 'Update document?' : 'Upload document?'),
        content: Text(
          isUpdate
              ? 'Save the changes to "${_titleController.text.trim()}"?'
              : 'Upload "${_titleController.text.trim()}" with ${_files.length} attached file${_files.length == 1 ? '' : 's'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(isUpdate ? 'Update' : 'Upload'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final branch = _branchName?.trim().isNotEmpty == true
        ? _branchName!.trim()
        : 'Main Branch';
    final department = _departmentName?.trim().isNotEmpty == true
        ? _departmentName!.trim()
        : 'IT';

    setState(() => _isSaving = true);
    try {
      final header = <String, dynamic>{
        'id': _editingHeaderId == null ? null : int.tryParse(_editingHeaderId!),
        'fileNo': _fileNoController.text.trim(),
        'title': _titleController.text.trim(),
        'subject': _subjectController.text.trim(),
        'categoryMaster': {'id': int.tryParse(_categoryId!) ?? _categoryId},
        'employee': {'id': widget.user.id},
        'qrPath': null,
      };

      final selectedFiles = <({String name, Uint8List bytes})>[];
      for (final file in _files) {
        selectedFiles.add((name: file.name, bytes: await file.readAsBytes()));
      }
      if (selectedFiles.any((file) => file.bytes.isEmpty)) {
        throw const ApiException('One or more selected files are empty.');
      }

      // Upload files first so the save transaction always receives valid paths.
      final uploaded = await _apiService.uploadDocumentFiles(
        user: widget.user,
        category: categoryName,
        year: _year!,
        version: _versionController.text.trim(),
        branch: branch,
        department: department,
        files: selectedFiles,
      );
      final filePaths = uploaded
          .map(
            (file) => <String, dynamic>{
              'displayName':
                  file['originalName'] ??
                  file['displayName'] ??
                  file['storedName'],
              'fileSizeBytes': file['fileSizeBytes'],
              'fileSizeHuman': file['fileSizeHuman'],
              'fileType': file['fileType'],
              'isWaitingRoomFile': false,
              'mimeType': null,
              'pageCounts': file['pageCount'] ?? file['pageCounts'],
              'path': file['path'],
              'version': _versionController.text.trim(),
              'waitingRoomId': null,
              'yearId': int.tryParse(yearId) ?? yearId,
            },
          )
          .toList(growable: false);

      if (_editingHeaderId == null) {
        try {
          await _apiService.saveDocument(
            user: widget.user,
            documentHeader: header,
            filePaths: filePaths,
            metadata: _metadataPayload,
          );
        } on ApiException catch (error) {
          throw ApiException(
            'Files uploaded, but the document record could not be saved: ${error.message}',
          );
        }
      } else {
        header['id'] = int.tryParse(_editingHeaderId!) ?? _editingHeaderId;
        try {
          await _apiService.updateDocument(
            user: widget.user,
            payload: {
              'documentHeader': header,
              'filePaths': filePaths,
              'metadata': const <Map<String, dynamic>>[],
              'deletedMetaDataIds': const <int>[],
            },
          );
        } on ApiException catch (error) {
          throw ApiException(
            'Files uploaded, but the document update failed: ${error.message}',
          );
        }
      }
      if (!mounted) return;
      showCenteredFeedback(
        context,
        message: _editingHeaderId == null
            ? 'Document uploaded successfully.'
            : 'Document updated successfully.',
      );
      if (widget.documentHeaderId != null) {
        Navigator.of(context).pop(true);
        return;
      }
      _reset();
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showCenteredFeedback(context, message: error.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _reset() {
    _fileNoController.clear();
    _titleController.clear();
    _subjectController.clear();
    _versionController.text = '1.0.0';
    setState(() {
      for (final entry in _metadata) {
        entry.dispose();
      }
      _metadata
        ..clear()
        ..add(_UploadMetadataEntry());
      _categoryId = null;
      _year = null;
      _editingHeaderId = null;
      _files = const [];
    });
  }

  List<Map<String, dynamic>> get _metadataPayload => [
    for (final entry in _metadata)
      if (entry.keyController.text.trim().isNotEmpty &&
          entry.valueController.text.trim().isNotEmpty)
        {
          'id': '',
          'key': entry.keyController.text.trim(),
          'value': entry.valueController.text.trim(),
        },
  ];

  Widget _metadataRow(_UploadMetadataEntry entry, int index) => LayoutBuilder(
    builder: (context, constraints) {
      final keyField = TextField(
        key: ValueKey('upload-metadata-key-$index'),
        controller: entry.keyController,
        decoration: const InputDecoration(labelText: 'Key'),
      );
      final valueField = TextField(
        key: ValueKey('upload-metadata-value-$index'),
        controller: entry.valueController,
        decoration: const InputDecoration(labelText: 'Value'),
      );
      final removeButton = IconButton(
        key: ValueKey('upload-metadata-remove-$index'),
        tooltip: 'Remove metadata',
        onPressed: _isSaving
            ? null
            : () => setState(() {
                _metadata.removeAt(index).dispose();
              }),
        icon: const Icon(Icons.delete_outline, color: Colors.red),
      );
      if (constraints.maxWidth < 520) {
        return Column(
          children: [
            keyField,
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: valueField),
                removeButton,
              ],
            ),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: keyField),
          const SizedBox(width: 12),
          Expanded(child: valueField),
          removeButton,
        ],
      );
    },
  );

  Widget _metadataSection() {
    if (_editingHeaderId != null) return const SizedBox.shrink();
    return Card(
      key: const ValueKey('upload-document-metadata'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Metadata (Optional)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (var index = 0; index < _metadata.length; index++) ...[
              _metadataRow(_metadata[index], index),
              if (index != _metadata.length - 1) const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('upload-metadata-add'),
                onPressed: _isSaving
                    ? null
                    : () =>
                          setState(() => _metadata.add(_UploadMetadataEntry())),
                icon: const Icon(Icons.add),
                label: const Text('Add Metadata'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startUpdate(DocumentModel document) async {
    final headerId = document.headerId;
    if (headerId == null) return;
    setState(() {
      _isSaving = true;
      _editingHeaderId = headerId;
      _fileNoController.text = document.id;
      _titleController.text = document.title;
      _subjectController.text = document.subject;
      _files = const [];
    });
    try {
      final next = await _apiService.getNextDocumentVersion(
        user: widget.user,
        documentHeaderId: headerId,
      );
      final version =
          next['version']?.toString() ??
          next['nextVersion']?.toString() ??
          next['documentVersion']?.toString();
      if (version != null && mounted) _versionController.text = version;
    } on ApiException catch (error) {
      if (mounted) {
        showCenteredFeedback(context, message: error.message, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    final categoryOptions = <String, String>{};
    for (final row in _categories) {
      final id = _value(row, const ['id', 'categoryId']);
      final name = _value(row, const ['categoryName', 'name']);
      if (id != null && name != null) categoryOptions[id] = name;
    }
    final yearOptions = <String>{};
    for (final row in _years) {
      final year = _value(row, const [
        'year',
        'yearName',
        'name',
        'yearId',
        'id',
      ]);
      if (year != null) yearOptions.add(year);
    }
    final sortedCategories = categoryOptions.entries.toList()
      ..sort(
        (first, second) =>
            first.value.toLowerCase().compareTo(second.value.toLowerCase()),
      );
    final sortedYears = yearOptions.toList()..sort();

    return Scaffold(
      appBar: DmsAppBar(
        title: _editingHeaderId == null ? 'Upload Document' : 'Update Document',
        actions: [
          if (_editingHeaderId != null)
            TextButton(
              onPressed: () {
                if (widget.documentHeaderId != null) {
                  Navigator.of(context).pop(false);
                } else {
                  _reset();
                }
              },
              child: const Text('Cancel'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Document details',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 900
                              ? 4
                              : constraints.maxWidth >= 520
                              ? 2
                              : 1;
                          final fieldWidth =
                              (constraints.maxWidth - 12 * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              SizedBox(
                                width: fieldWidth,
                                child: TextField(
                                  controller: _fileNoController,
                                  decoration: const InputDecoration(
                                    labelText: 'File Number',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: TextField(
                                  controller: _titleController,
                                  decoration: const InputDecoration(
                                    labelText: 'Title',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: TextField(
                                  controller: _subjectController,
                                  decoration: const InputDecoration(
                                    labelText: 'Subject',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: DropdownButtonFormField<String>(
                                  key: const ValueKey(
                                    'upload-category-dropdown',
                                  ),
                                  initialValue: _categoryId,
                                  isExpanded: true,
                                  menuMaxHeight: 320,
                                  borderRadius: BorderRadius.circular(12),
                                  dropdownColor: Colors.white,
                                  elevation: 8,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                  ),
                                  hint: const Text('Select a category'),
                                  decoration: const InputDecoration(
                                    labelText: 'Category',
                                  ),
                                  items: sortedCategories
                                      .map(
                                        (entry) => DropdownMenuItem(
                                          value: entry.key,
                                          child: Text(
                                            entry.value,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: sortedCategories.isEmpty
                                      ? null
                                      : (value) =>
                                            setState(() => _categoryId = value),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: DropdownButtonFormField<String>(
                                  key: const ValueKey('upload-year-dropdown'),
                                  initialValue: _year,
                                  isExpanded: true,
                                  menuMaxHeight: 320,
                                  borderRadius: BorderRadius.circular(12),
                                  dropdownColor: Colors.white,
                                  elevation: 8,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                  ),
                                  hint: const Text('Select a year'),
                                  decoration: const InputDecoration(
                                    labelText: 'Year',
                                  ),
                                  items: sortedYears
                                      .map(
                                        (year) => DropdownMenuItem(
                                          value: year,
                                          child: Text(
                                            year,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: sortedYears.isEmpty
                                      ? null
                                      : (value) =>
                                            setState(() => _year = value),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: TextField(
                                  controller: _versionController,
                                  decoration: const InputDecoration(
                                    labelText: 'Version',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Branch',
                                    enabled: false,
                                    filled: true,
                                    fillColor: Color(0xFFE5E7EB),
                                  ),
                                  child: Text(_branchName ?? 'Main Branch'),
                                ),
                              ),
                              SizedBox(
                                width: fieldWidth,
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Department',
                                  ),
                                  child: Text(_departmentName ?? 'IT'),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _metadataSection(),
              if (_editingHeaderId == null) const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _pickFiles,
                  icon: const Icon(Icons.attach_file),
                  label: const Text('Add File'),
                ),
              ),
              if (_files.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (var index = 0; index < _files.length; index++)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.insert_drive_file_outlined),
                    title: Text(
                      _files[index].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove file',
                      onPressed: _isSaving
                          ? null
                          : () => setState(() {
                              _files = [..._files]..removeAt(index);
                            }),
                      icon: const Icon(Icons.close),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          _editingHeaderId == null
                              ? 'Upload Document'
                              : 'Update Document',
                        ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Pending Documents',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (_pending.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No pending documents'),
                  ),
                )
              else
                for (final document in _pending)
                  Card(
                    child: ListTile(
                      title: Text(document.title),
                      subtitle: Text(
                        '${document.id} • ${document.subject.isNotEmpty ? document.subject : 'No subject'}',
                      ),
                      trailing: TextButton(
                        onPressed: () => _startUpdate(document),
                        child: const Text('Update'),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UploadMetadataEntry {
  final keyController = TextEditingController();
  final valueController = TextEditingController();

  void dispose() {
    keyController.dispose();
    valueController.dispose();
  }
}
