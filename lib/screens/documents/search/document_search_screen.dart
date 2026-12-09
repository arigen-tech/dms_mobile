import 'package:flutter/material.dart';

import '../../../models/dashboard_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/page_header.dart';

class DocumentSearchScreen extends StatefulWidget {
  const DocumentSearchScreen({super.key, required this.user, this.apiService});

  final UserModel user;
  final ApiService? apiService;

  @override
  State<DocumentSearchScreen> createState() => _DocumentSearchScreenState();
}

class _DocumentSearchScreenState extends State<DocumentSearchScreen> {
  static const _pageSize = 5;

  late final ApiService _apiService;
  late final bool _ownsApiService;
  final _fileNoController = TextEditingController();
  final _titleController = TextEditingController();
  final _subjectController = TextEditingController();
  final _versionController = TextEditingController();
  final List<_MetadataEntry> _metadata = [_MetadataEntry()];

  UserModel? _activeUser;
  List<Map<String, dynamic>> _branches = const [];
  List<Map<String, dynamic>> _departments = const [];
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _years = const [];
  List<Map<String, dynamic>> _results = const [];
  int? _branchId;
  int? _departmentId;
  int? _categoryId;
  int? _yearId;
  String? _loadError;
  String? _departmentError;
  String? _searchError;
  bool _isLoading = true;
  bool _isLoadingDepartments = false;
  bool _isSearching = false;
  bool _hasSearched = false;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadContext();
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

  Future<void> _loadContext() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _departmentError = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: widget.user);
      final contextData = await Future.wait<Object>([
        _apiService.getEmployeeProfile(user: activeUser),
        _apiService.getAllYears(user: activeUser),
        _apiService.getAllBranches(user: activeUser),
        _apiService.getAllCategories(user: activeUser),
      ]);
      final profile = contextData[0] as EmployeeProfile;
      final years = contextData[1] as List<Map<String, dynamic>>;
      final branches = contextData[2] as List<Map<String, dynamic>>;
      final categories = contextData[3] as List<Map<String, dynamic>>;
      final branchId = _profileBranchId(profile, activeUser, branches);
      final departments = branchId == null
          ? <Map<String, dynamic>>[]
          : await _apiService.getDepartmentsByBranch(
              user: activeUser,
              branchId: '$branchId',
            );
      if (!mounted) return;
      setState(() {
        _activeUser = activeUser;
        _years = years;
        _branches = branches;
        _categories = categories;
        _departments = departments;
        _branchId = branchId;
        _departmentId = null;
        _categoryId = null;
        _yearId = null;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int? _profileBranchId(
    EmployeeProfile profile,
    UserModel activeUser,
    List<Map<String, dynamic>> branches,
  ) {
    final profileId = int.tryParse(profile.branchId?.trim() ?? '');
    final branchName = (profile.branchName ?? activeUser.branchName)
        ?.trim()
        .toLowerCase();
    for (final branch in branches) {
      final id = _rowId(branch, const [
        'id',
        'branchId',
        'branchID',
        'branchMasterId',
        'branchMasterID',
      ]);
      if (id != null &&
          (id == profileId ||
              _rowLabel(branch, const [
                    'branchName',
                    'branchMasterName',
                    'name',
                    'branch',
                  ])?.toLowerCase() ==
                  branchName)) {
        return id;
      }
    }
    return null;
  }

  Future<void> _selectBranch(int? branchId) async {
    setState(() {
      _branchId = branchId;
      _departmentId = null;
      _departments = const [];
      _departmentError = null;
      _isLoadingDepartments = branchId != null;
    });
    if (branchId == null) return;

    try {
      final activeUser = _activeUser;
      if (activeUser == null) {
        throw const ApiException('The active account role is not available.');
      }
      final departments = await _apiService.getDepartmentsByBranch(
        user: activeUser,
        branchId: '$branchId',
      );
      if (!mounted || _branchId != branchId) return;
      setState(() {
        _departments = departments;
        _isLoadingDepartments = false;
      });
    } on ApiException catch (error) {
      if (!mounted || _branchId != branchId) return;
      setState(() {
        _departmentError = error.message;
        _isLoadingDepartments = false;
      });
    } on FormatException catch (error) {
      if (!mounted || _branchId != branchId) return;
      setState(() {
        _departmentError = error.message;
        _isLoadingDepartments = false;
      });
    }
  }

  Future<void> _search() async {
    final user = _activeUser;
    if (user == null) {
      setState(
        () => _searchError = 'The active account role is not available.',
      );
      return;
    }

    final metadata = _metadata
        .map((entry) => entry.toJson())
        .whereType<Map<String, String>>()
        .toList(growable: false);
    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _searchError = null;
      _results = const [];
    });
    try {
      final response = await _apiService.searchDocuments(
        user: user,
        fileNo: _fileNoController.text.trim(),
        title: _titleController.text.trim(),
        subject: _subjectController.text.trim(),
        version: _versionController.text.trim(),
        categoryId: _categoryId,
        branchId: _branchId,
        departmentId: _departmentId,
        metadata: metadata,
        page: 0,
        size: _pageSize,
        yearId: _yearId,
      );
      if (mounted) {
        setState(() => _results = _extractRows(response));
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _searchError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _searchError = error.message);
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  List<Map<String, dynamic>> _extractRows(dynamic response) {
    if (response is List) {
      return response
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
    }
    if (response is Map) {
      for (final key in const [
        'response',
        'data',
        'content',
        'items',
        'documents',
        'results',
        'records',
      ]) {
        dynamic value;
        for (final entry in response.entries) {
          if (_normalize(entry.key.toString()) == key) {
            value = entry.value;
            break;
          }
        }
        if (value != null) {
          final rows = _extractRows(value);
          if (rows.isNotEmpty || value is List) return rows;
        }
      }
    }
    return const [];
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  int? _rowId(Map<String, dynamic> row, List<String> keys) {
    final normalizedKeys = keys.map(_normalize).toSet();
    for (final entry in row.entries) {
      if (!normalizedKeys.contains(_normalize(entry.key))) continue;
      if (entry.value is Map) {
        final nested = Map<String, dynamic>.from(entry.value as Map);
        final nestedId = _rowId(nested, const ['id', 'value']);
        if (nestedId != null) return nestedId;
      }
      final id = int.tryParse('${entry.value}'.trim());
      if (id != null && id > 0) return id;
    }
    return null;
  }

  String? _rowLabel(Map<String, dynamic> row, List<String> keys) {
    final normalizedKeys = keys.map(_normalize).toSet();
    for (final entry in row.entries) {
      if (!normalizedKeys.contains(_normalize(entry.key))) continue;
      if (entry.value is Map) {
        final nested = Map<String, dynamic>.from(entry.value as Map);
        return _rowLabel(nested, const [
          'name',
          'branchName',
          'departmentName',
          'categoryName',
          'yearName',
        ]);
      }
      final value = entry.value?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  Widget _textFilter({
    required String label,
    required String keyName,
    required TextEditingController controller,
  }) => TextField(
    key: ValueKey(keyName),
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  );

  Widget _dropdownFilter({
    required String label,
    required String keyName,
    required List<Map<String, dynamic>> rows,
    required List<String> idKeys,
    required List<String> nameKeys,
    required int? selectedId,
    required String allLabel,
    required ValueChanged<int?>? onChanged,
  }) {
    final options = <int, String>{};
    for (final row in rows) {
      final id = _rowId(row, idKeys);
      if (id != null) {
        options.putIfAbsent(id, () => _rowLabel(row, nameKeys) ?? '$id');
      }
    }
    return DropdownButtonFormField<int?>(
      key: ValueKey(keyName),
      initialValue: selectedId,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        enabled: onChanged != null,
        filled: onChanged == null,
        fillColor: onChanged == null ? const Color(0xFFE5E7EB) : null,
        border: const OutlineInputBorder(),
      ),
      items: [
        DropdownMenuItem<int?>(value: null, child: Text(allLabel)),
        ...options.entries.map(
          (entry) => DropdownMenuItem<int?>(
            value: entry.key,
            child: Text(entry.value, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
      onChanged: onChanged,
    );
  }

  Widget _filterFields() => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1000
          ? 4
          : constraints.maxWidth >= 600
          ? 2
          : 1;
      final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          SizedBox(
            width: width,
            child: _textFilter(
              label: 'File No',
              keyName: 'document-search-file-no',
              controller: _fileNoController,
            ),
          ),
          SizedBox(
            width: width,
            child: _textFilter(
              label: 'Title',
              keyName: 'document-search-title',
              controller: _titleController,
            ),
          ),
          SizedBox(
            width: width,
            child: _textFilter(
              label: 'Subject',
              keyName: 'document-search-subject',
              controller: _subjectController,
            ),
          ),
          SizedBox(
            width: width,
            child: _textFilter(
              label: 'Version',
              keyName: 'document-search-version',
              controller: _versionController,
            ),
          ),
          SizedBox(
            width: width,
            child: _dropdownFilter(
              label: 'Category',
              keyName: 'document-search-category',
              rows: _categories,
              idKeys: const [
                'id',
                'categoryId',
                'categoryID',
                'categoryMasterId',
              ],
              nameKeys: const [
                'categoryName',
                'categoryMasterName',
                'name',
                'category',
              ],
              selectedId: _categoryId,
              allLabel: 'All Categories',
              onChanged: (value) => setState(() => _categoryId = value),
            ),
          ),
          SizedBox(
            width: width,
            child: _dropdownFilter(
              label: 'Branch',
              keyName: 'document-search-branch',
              rows: _branches,
              idKeys: const [
                'id',
                'branchId',
                'branchID',
                'branchMasterId',
                'branchMasterID',
              ],
              nameKeys: const [
                'branchName',
                'branchMasterName',
                'name',
                'branch',
              ],
              selectedId: _branchId,
              allLabel: 'All Branches',
              onChanged: _isLoadingDepartments
                  ? null
                  : (value) => _selectBranch(value),
            ),
          ),
          SizedBox(
            width: width,
            child: _dropdownFilter(
              label: _isLoadingDepartments
                  ? 'Loading departments...'
                  : 'Department',
              keyName: 'document-search-department',
              rows: _departments,
              idKeys: const [
                'id',
                'departmentId',
                'departmentID',
                'departmentMasterId',
                'departmentMasterID',
              ],
              nameKeys: const [
                'departmentName',
                'departmentMasterName',
                'name',
                'department',
              ],
              selectedId: _departmentId,
              allLabel: 'All Departments',
              onChanged: _branchId == null || _isLoadingDepartments
                  ? null
                  : (value) => setState(() => _departmentId = value),
            ),
          ),
          SizedBox(
            width: width,
            child: _dropdownFilter(
              label: 'Year',
              keyName: 'document-search-year',
              rows: _years,
              idKeys: const ['id', 'yearId', 'yearID', 'yearMasterId'],
              nameKeys: const ['yearName', 'financialYear', 'year', 'name'],
              selectedId: _yearId,
              allLabel: 'All Years',
              onChanged: (value) => setState(() => _yearId = value),
            ),
          ),
        ],
      );
    },
  );

  Widget _metadataRow(_MetadataEntry entry, int index) => LayoutBuilder(
    builder: (context, constraints) {
      final keyField = TextField(
        key: ValueKey('document-search-metadata-key-$index'),
        controller: entry.keyController,
        decoration: const InputDecoration(
          labelText: 'Key',
          border: OutlineInputBorder(),
        ),
      );
      final valueField = TextField(
        key: ValueKey('document-search-metadata-value-$index'),
        controller: entry.valueController,
        decoration: const InputDecoration(
          labelText: 'Value',
          border: OutlineInputBorder(),
        ),
      );
      final remove = IconButton(
        key: ValueKey('document-search-metadata-remove-$index'),
        tooltip: 'Remove metadata',
        onPressed: () {
          setState(() {
            _metadata.removeAt(index).dispose();
          });
        },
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
                remove,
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
          remove,
        ],
      );
    },
  );

  Widget _resultCard(Map<String, dynamic> result, int index) {
    final title =
        _rowLabel(result, const [
          'title',
          'documentName',
          'fileName',
          'fileNo',
          'name',
        ]) ??
        'Document result ${index + 1}';
    final fields = <String>[
      for (final (label, keys) in const <(String, List<String>)>[
        ('File No', ['fileNo', 'fileNumber']),
        ('Subject', ['subject']),
        ('Version', ['version']),
        ('Category', ['categoryName', 'category']),
        ('Branch', ['branchName', 'branch']),
        ('Department', ['departmentName', 'department']),
        ('Year', ['yearName', 'year']),
      ])
        if (_rowLabel(result, keys) case final String value) '$label: $value',
    ];
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.description_outlined)),
        title: Text(title),
        subtitle: fields.isEmpty ? null : Text(fields.join(' • ')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const DmsAppBar(title: 'Document Search'),
    body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _loadError != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _loadContext,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const PageHeader(
                title: 'Search Documents',
                subtitle:
                    'Search files by document details, organisation, year, or metadata.',
                icon: Icons.search,
                compact: true,
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _filterFields(),
                      if (_departmentError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _departmentError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Card(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Metadata Filters',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 12),
                              for (
                                var index = 0;
                                index < _metadata.length;
                                index++
                              ) ...[
                                _metadataRow(_metadata[index], index),
                                if (index != _metadata.length - 1)
                                  const SizedBox(height: 10),
                              ],
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  key: const ValueKey(
                                    'document-search-add-metadata',
                                  ),
                                  onPressed: () => setState(
                                    () => _metadata.add(_MetadataEntry()),
                                  ),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add Metadata'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          key: const ValueKey('document-search-submit'),
                          onPressed: _isSearching ? null : _search,
                          icon: _isSearching
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.search),
                          label: Text(_isSearching ? 'Searching...' : 'Search'),
                        ),
                      ),
                      if (_searchError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _searchError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_hasSearched && !_isSearching && _searchError == null) ...[
                const SizedBox(height: 14),
                Text(
                  'Search Results',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (_results.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No matching documents found.'),
                    ),
                  )
                else
                  for (var index = 0; index < _results.length; index++)
                    _resultCard(_results[index], index),
              ],
            ],
          ),
  );
}

class _MetadataEntry {
  final keyController = TextEditingController();
  final valueController = TextEditingController();

  Map<String, String>? toJson() {
    final key = keyController.text.trim();
    final value = valueController.text.trim();
    if (key.isEmpty || value.isEmpty) return null;
    return {'key': key, 'value': value};
  }

  void dispose() {
    keyController.dispose();
    valueController.dispose();
  }
}
