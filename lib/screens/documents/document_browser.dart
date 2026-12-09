import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/document_model.dart';
import '../../widgets/common/empty_state.dart';
import '../../widgets/common/page_header.dart';

class ParsedFileName {
  const ParsedFileName({
    required this.displayName,
    required this.version,
    required this.year,
    required this.date,
    required this.extension,
  });

  final String displayName;
  final String? version;
  final String? year;
  final DateTime? date;
  final String extension;
}

ParsedFileName parseFileName(String raw) {
  final fileName = raw.trim().split(RegExp(r'[/\\]')).last;
  final dot = fileName.lastIndexOf('.');
  final extension = dot >= 0 && dot < fileName.length - 1
      ? fileName.substring(dot + 1).toLowerCase()
      : '';
  final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
  final parts = stem.split('_');

  for (var index = 2; index < parts.length - 1; index++) {
    final datePart = parts[index];
    if (!RegExp(r'^\d{8}$').hasMatch(datePart)) continue;
    final yearPart = parts[index - 2];
    final version = parts[index - 1];
    if (!RegExp(r'^\d{4}$').hasMatch(yearPart) ||
        !RegExp(
          r'^(?:[a-z])?\d+(?:\.\d+)*$',
          caseSensitive: false,
        ).hasMatch(version)) {
      continue;
    }

    final date = DateTime.tryParse(
      '${datePart.substring(0, 4)}-${datePart.substring(4, 6)}-'
      '${datePart.substring(6, 8)}',
    );
    return ParsedFileName(
      displayName: parts.take(index - 2).join(' ').replaceAll('_', ' '),
      version: version,
      year: yearPart,
      date: date,
      extension: extension,
    );
  }

  return ParsedFileName(
    displayName: stem.replaceAll('_', ' ').trim(),
    version: null,
    year: null,
    date: null,
    extension: extension,
  );
}

class DocumentBrowserScreen extends StatefulWidget {
  const DocumentBrowserScreen({
    super.key,
    required this.title,
    this.status,
    this.documents,
    this.branchOptions = const [],
    this.departmentOptions = const [],
    this.initialBranch,
    this.initialDepartment,
    this.showBranchFilter = true,
    this.showDepartmentFilter = true,
    this.filterDocumentsByScope = true,
    this.lockBranchFilter = false,
    this.lockDepartmentFilter = false,
    this.departmentFilterRequiresBranch = false,
    this.onBranchChanged,
    this.onDepartmentChanged,
    this.onViewDocument,
    this.onShareDocument,
    this.onRestoreDocument,
    this.loadingShareIds = const {},
    this.loadingRestoreIds = const {},
    this.showHeader = true,
    this.showSearch = true,
    this.showTextSearch = true,
    this.showFileTypeFilter = true,
    this.showFileNameFilter = false,
    this.showSearchButton = false,
    this.includeDocumentDepartmentsInFilter = true,
    this.onSearch,
  });

  final String title;
  final DocumentStatus? status;
  final List<DocumentModel>? documents;
  final List<String> branchOptions;
  final List<String> departmentOptions;
  final String? initialBranch;
  final String? initialDepartment;
  final bool showBranchFilter;
  final bool showDepartmentFilter;
  final bool filterDocumentsByScope;
  final bool lockBranchFilter;
  final bool lockDepartmentFilter;
  final bool departmentFilterRequiresBranch;
  final ValueChanged<String>? onBranchChanged;
  final ValueChanged<String>? onDepartmentChanged;
  final ValueChanged<DocumentModel>? onViewDocument;
  final ValueChanged<DocumentModel>? onShareDocument;
  final ValueChanged<DocumentModel>? onRestoreDocument;
  final Set<String> loadingShareIds;
  final Set<String> loadingRestoreIds;
  final bool showHeader;
  final bool showSearch;
  final bool showTextSearch;
  final bool showFileTypeFilter;
  final bool showFileNameFilter;
  final bool showSearchButton;
  final bool includeDocumentDepartmentsInFilter;
  final Future<void> Function(String branch, String department)? onSearch;

  @override
  State<DocumentBrowserScreen> createState() => _DocumentBrowserScreenState();
}

class _DocumentBrowserScreenState extends State<DocumentBrowserScreen> {
  static const _allFilter = '*';
  final _search = TextEditingController();
  String _fileType = _allFilter;
  String _branch = _allFilter;
  String _department = _allFilter;
  String _appliedBranch = _allFilter;
  String _appliedDepartment = _allFilter;
  String? _fileName;

  @override
  void initState() {
    super.initState();
    _branch = widget.initialBranch ?? _allFilter;
    _department = widget.initialDepartment ?? _allFilter;
    _appliedBranch = _branch;
    _appliedDepartment = _department;
  }

  @override
  void didUpdateWidget(covariant DocumentBrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialBranch != widget.initialBranch) {
      _branch = widget.initialBranch ?? _allFilter;
      if (!widget.showSearchButton) _appliedBranch = _branch;
    }
    if (oldWidget.initialDepartment != widget.initialDepartment) {
      _department = widget.initialDepartment ?? _allFilter;
      if (!widget.showSearchButton) _appliedDepartment = _department;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sourceDocuments = widget.documents ?? const <DocumentModel>[];
    final fileTypes =
        sourceDocuments
            .map((document) => document.fileType.trim())
            .where((type) => type.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final departments = {
      ...widget.departmentOptions.where(
        (department) =>
            department.trim().isNotEmpty && department != 'All departments',
      ),
      if (widget.includeDocumentDepartmentsInFilter)
        ...sourceDocuments
            .map((document) => document.department.trim())
            .where((department) => department.isNotEmpty),
    }.toList()..sort();
    final fileNames =
        sourceDocuments
            .expand((doc) => [doc.title, ..._documentFiles(doc)])
            .where((name) => name.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final docs = sourceDocuments.where((doc) {
      final matchesStatus =
          widget.status == null || doc.status == widget.status;
      final query = widget.showTextSearch ? _search.text.toLowerCase() : '';
      final searchableText = [
        doc.id,
        doc.headerId,
        doc.title,
        doc.subject,
        doc.category,
        doc.branch,
        doc.department,
        doc.owner,
        doc.fileType,
        doc.size,
        doc.status.name,
        doc.attachmentCount,
        doc.updatedAt.toIso8601String(),
        doc.originalFilePath,
        ...doc.documentDetailIds,
        ...doc.pendingFileNames,
        ...doc.attachments.expand(
          (attachment) =>
              attachment.entries.map((entry) => '${entry.key} ${entry.value}'),
        ),
        ...doc.duplicateFiles.expand(
          (duplicate) =>
              duplicate.entries.map((entry) => '${entry.key} ${entry.value}'),
        ),
      ].join(' ').toLowerCase();
      final matchesText = query.isEmpty || searchableText.contains(query);
      final matchesType =
          !widget.showFileTypeFilter ||
          _fileType == _allFilter ||
          doc.fileType == _fileType;
      final branch = widget.showSearchButton ? _appliedBranch : _branch;
      final department = widget.showSearchButton
          ? _appliedDepartment
          : _department;
      final matchesBranch =
          !widget.filterDocumentsByScope ||
          branch == _allFilter ||
          doc.branch == branch;
      final matchesDepartment =
          !widget.filterDocumentsByScope ||
          department == _allFilter ||
          doc.department == department;
      final matchesFileName =
          _fileName == null ||
          doc.title == _fileName ||
          doc.pendingFileNames.contains(_fileName);
      return matchesStatus &&
          matchesText &&
          matchesType &&
          matchesBranch &&
          matchesDepartment &&
          matchesFileName;
    }).toList();
    final showBranchFilter =
        widget.showBranchFilter &&
        (widget.lockBranchFilter || widget.branchOptions.length > 1);
    final showDepartmentFilter =
        widget.showDepartmentFilter &&
        (widget.lockDepartmentFilter ||
            departments.length > 1 ||
            widget.departmentOptions.contains('All departments'));

    final narrow = MediaQuery.sizeOf(context).width < 480;
    final compactMobileFilters =
        narrow && MediaQuery.sizeOf(context).width >= 350;
    final pendingSearch = widget.status == DocumentStatus.pending;
    return Column(
      children: [
        if (widget.showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: PageHeader(
              key: narrow ? const ValueKey('document-compact-header') : null,
              title: widget.title,
              subtitle:
                  'Search, filter and open documents from your workspace.',
              icon: _headerIcon,
              trailing: CountBadge(label: 'RECORDS', value: '${docs.length}'),
              compact: MediaQuery.sizeOf(context).width < 900,
            ),
          ),
        if (widget.showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: Container(
              key: const ValueKey('document-filters'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryDark.withValues(alpha: 0.045),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 3),
                    child: Text(
                      'FIND DOCUMENTS',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  if (widget.showTextSearch || widget.showFileTypeFilter)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final searchField = TextField(
                          key: const ValueKey('document-search-field'),
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Search documents',
                            prefixIcon: const Icon(Icons.search_rounded),
                            filled: true,
                            fillColor: const Color(0xFFF4F7FB),
                            isDense: true,
                            prefixIconConstraints: pendingSearch
                                ? const BoxConstraints(
                                    minWidth: 52,
                                    minHeight: 48,
                                  )
                                : null,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: pendingSearch ? 18 : 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        );
                        final typeFilter = DropdownButtonFormField<String>(
                          key: const ValueKey('file-type-filter'),
                          isExpanded: true,
                          menuMaxHeight: 320,
                          borderRadius: BorderRadius.circular(12),
                          dropdownColor: Colors.white,
                          elevation: 8,
                          itemHeight: 48,
                          initialValue: fileTypes.contains(_fileType)
                              ? _fileType
                              : _allFilter,
                          decoration: _filterDecoration(
                            'File type',
                            compact: narrow,
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: _allFilter,
                              child: Text('All types'),
                            ),
                            ...fileTypes.map(
                              (type) => DropdownMenuItem<String>(
                                value: type,
                                child: Text(type),
                              ),
                            ),
                          ],
                          onChanged: (value) => setState(() {
                            if (value != null) _fileType = value;
                          }),
                        );

                        if (!widget.showTextSearch) {
                          return typeFilter;
                        }
                        if (!widget.showFileTypeFilter) {
                          return searchField;
                        }
                        if (constraints.maxWidth < 480) {
                          return Column(
                            children: [
                              searchField,
                              const SizedBox(height: 12),
                              if (compactMobileFilters &&
                                  widget.showFileNameFilter)
                                Row(
                                  children: [
                                    Expanded(child: typeFilter),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _fileNameFilter(
                                        fileNames,
                                        compact: true,
                                      ),
                                    ),
                                  ],
                                )
                              else
                                typeFilter,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: searchField),
                            const SizedBox(width: 10),
                            SizedBox(width: 132, child: typeFilter),
                          ],
                        );
                      },
                    ),
                  if (widget.showFileNameFilter && !compactMobileFilters) ...[
                    const SizedBox(height: 12),
                    _fileNameFilter(fileNames, compact: narrow),
                  ],
                  if (showBranchFilter || showDepartmentFilter) ...[
                    const SizedBox(height: 12),
                    compactMobileFilters &&
                            showBranchFilter &&
                            showDepartmentFilter
                        ? Row(
                            children: [
                              Expanded(
                                child: _branchFilterWidget(
                                  departments,
                                  compact: true,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _departmentFilterWidget(
                                  departments,
                                  compact: true,
                                  enabled:
                                      !widget.departmentFilterRequiresBranch ||
                                      _branch != _allFilter,
                                ),
                              ),
                            ],
                          )
                        : narrow
                        ? Column(
                            children: [
                              if (showBranchFilter)
                                _branchFilterWidget(departments, compact: true),
                              if (showBranchFilter && showDepartmentFilter)
                                const SizedBox(height: 12),
                              if (showDepartmentFilter)
                                _departmentFilterWidget(
                                  departments,
                                  compact: true,
                                  enabled:
                                      !widget.departmentFilterRequiresBranch ||
                                      _branch != _allFilter,
                                ),
                            ],
                          )
                        : Row(
                            children: [
                              if (showBranchFilter)
                                Expanded(
                                  child: _branchFilterWidget(departments),
                                ),
                              if (showBranchFilter && showDepartmentFilter)
                                const SizedBox(width: 12),
                              if (showDepartmentFilter)
                                Expanded(
                                  child: _departmentFilterWidget(
                                    departments,
                                    enabled:
                                        !widget
                                            .departmentFilterRequiresBranch ||
                                        _branch != _allFilter,
                                  ),
                                ),
                            ],
                          ),
                  ],
                  if (widget.showSearchButton) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        key: const ValueKey('document-filter-search'),
                        onPressed: () async {
                          setState(() {
                            _appliedBranch = _branch;
                            _appliedDepartment = _department;
                          });
                          await widget.onSearch?.call(_branch, _department);
                        },
                        child: const Text('Search'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        Expanded(
          child: docs.isEmpty
              ? const EmptyState(
                  title: 'No documents found',
                  message: 'Try changing your search or filters.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final document = docs[index];
                    return _DocumentTile(
                      document: document,
                      onTap: widget.onViewDocument == null
                          ? () => _showDetails(context, document)
                          : () => widget.onViewDocument!(document),
                      onShare: widget.onShareDocument == null
                          ? null
                          : () => widget.onShareDocument!(document),
                      onRestore: widget.onRestoreDocument == null
                          ? null
                          : () => widget.onRestoreDocument!(document),
                      isShareLoading:
                          document.headerId != null &&
                          widget.loadingShareIds.contains(document.headerId),
                      isRestoreLoading:
                          (document.trashStatusId ?? document.headerId) !=
                              null &&
                          widget.loadingRestoreIds.contains(
                            document.trashStatusId ?? document.headerId,
                          ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  IconData get _headerIcon => switch (widget.status) {
    DocumentStatus.pending => Icons.pending_actions_outlined,
    DocumentStatus.approved => Icons.verified_outlined,
    DocumentStatus.rejected => Icons.cancel_outlined,
    DocumentStatus.trash => Icons.delete_outline,
    DocumentStatus.shared => Icons.share_outlined,
    null => Icons.folder_copy_outlined,
  };

  Widget _fileNameFilter(List<String> fileNames, {required bool compact}) =>
      DropdownButtonFormField<String?>(
        key: const ValueKey('file-name-filter'),
        isExpanded: true,
        menuMaxHeight: 320,
        borderRadius: BorderRadius.circular(12),
        dropdownColor: Colors.white,
        elevation: 8,
        itemHeight: 48,
        initialValue: _fileName,
        decoration: _filterDecoration('File name', compact: compact),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('All file names'),
          ),
          ...fileNames.map(
            (name) => DropdownMenuItem<String?>(
              value: name,
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
        onChanged: (value) => setState(() => _fileName = value),
      );

  Widget _branchFilterWidget(
    List<String> departments, {
    bool compact = false,
  }) => DropdownButtonFormField<String>(
    key: const ValueKey('branch-filter'),
    isExpanded: true,
    menuMaxHeight: 320,
    borderRadius: BorderRadius.circular(12),
    dropdownColor: Colors.white,
    elevation: 8,
    itemHeight: 48,
    initialValue: widget.branchOptions.contains(_branch)
        ? _branch
        : widget.lockBranchFilter && widget.branchOptions.isNotEmpty
        ? widget.branchOptions.first
        : _allFilter,
    decoration: _filterDecoration('Branch', compact: compact),
    items: [
      if (!widget.lockBranchFilter)
        const DropdownMenuItem(value: _allFilter, child: Text('All branches')),
      ...widget.branchOptions
          .where((branch) => branch != 'All branches')
          .map(
            (branch) => DropdownMenuItem(
              value: branch,
              child: Text(branch, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
    ],
    onChanged: widget.lockBranchFilter
        ? null
        : (value) {
            if (value == null) return;
            setState(() {
              _branch = value;
              _department = _allFilter;
            });
            widget.onBranchChanged?.call(value);
          },
  );

  Widget _departmentFilterWidget(
    List<String> departments, {
    bool compact = false,
    bool enabled = true,
  }) => DropdownButtonFormField<String>(
    key: const ValueKey('department-filter'),
    isExpanded: true,
    menuMaxHeight: 320,
    borderRadius: BorderRadius.circular(12),
    dropdownColor: Colors.white,
    elevation: 8,
    itemHeight: 48,
    initialValue: departments.contains(_department)
        ? _department
        : widget.lockDepartmentFilter && departments.isNotEmpty
        ? departments.first
        : _allFilter,
    decoration: _filterDecoration('Department', compact: compact).copyWith(
      enabled: enabled,
      fillColor: enabled ? const Color(0xFFF4F7FB) : const Color(0xFFE5E7EB),
    ),
    items: [
      if (!widget.lockDepartmentFilter)
        const DropdownMenuItem(
          value: _allFilter,
          child: Text('All departments'),
        ),
      ...departments.map(
        (department) => DropdownMenuItem(
          value: department,
          child: Text(department, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    ],
    onChanged: widget.lockDepartmentFilter || !enabled
        ? null
        : (value) {
            if (value == null) return;
            setState(() => _department = value);
            widget.onDepartmentChanged?.call(value);
          },
  );

  InputDecoration _filterDecoration(String label, {bool compact = false}) =>
      InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFF4F7FB),
        contentPadding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.accent, width: 1.2),
        ),
      );

  void _showDetails(BuildContext context, DocumentModel document) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                document.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text('Document ID: ${document.id}'),
              Text('Status: ${_statusLabel(document.status)}'),
              Text('Owner: ${document.owner}'),
              Text('Department: ${document.department}'),
              Text('File: ${document.fileType} • ${document.size}'),
              Text(
                'Updated: ${document.updatedAt.toLocal().toString().split(' ').first}',
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({
    required this.document,
    required this.onTap,
    this.onShare,
    this.onRestore,
    this.isShareLoading = false,
    this.isRestoreLoading = false,
  });
  final DocumentModel document;
  final VoidCallback onTap;
  final VoidCallback? onShare;
  final VoidCallback? onRestore;
  final bool isShareLoading;
  final bool isRestoreLoading;

  @override
  Widget build(BuildContext context) {
    final files = _documentFiles(document);
    final latestFile = files.isEmpty ? null : files.first;
    final parsedLatest = latestFile == null ? null : parseFileName(latestFile);
    final tint = switch (document.status) {
      DocumentStatus.pending => AppColors.pending,
      DocumentStatus.approved => AppColors.approved,
      DocumentStatus.rejected => AppColors.rejected,
      DocumentStatus.trash => AppColors.trash,
      DocumentStatus.shared => AppColors.accent,
    };
    final statusLabel = _statusLabel(document.status);
    final semanticLabel = [
      document.title,
      'File number ${document.id}',
      if (document.department.isNotEmpty) document.department,
      'Uploaded ${_formatDate(context, document.updatedAt)}',
      if (document.owner.isNotEmpty) 'by ${document.owner}',
      statusLabel,
    ].join(', ');

    return Semantics(
      button: true,
      label: semanticLabel,
      child: Card(
        color: Colors.white,
        elevation: 1,
        shadowColor: AppColors.primaryDark.withValues(alpha: 0.07),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: .11),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(
                        _fileTypeIcon(
                          parsedLatest?.extension ?? document.fileType,
                        ),
                        color: tint,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            document.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'File No. ${document.id} • ${document.department}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Transform.translate(
                      offset: const Offset(0, -8),
                      child: _StatusChip(label: statusLabel, color: tint),
                    ),
                    if (onShare != null)
                      isShareLoading
                          ? const SizedBox(
                              width: 48,
                              height: 48,
                              child: Padding(
                                padding: EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : IconButton(
                              tooltip: 'View shares',
                              onPressed: onShare,
                              icon: const Icon(Icons.share_outlined),
                            ),
                  ],
                ),
                if (latestFile != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        _fileTypeIcon(parsedLatest!.extension),
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiddleEllipsisText(
                          fileName: latestFile,
                          extension: parsedLatest.extension,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (files.length > 1) ...[
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Show ${files.length} file versions',
                          child: ActionChip(
                            label: Text('+${files.length - 1} more versions'),
                            onPressed: () => _showVersions(context, files),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _CardMetadata(
                      label: 'Uploaded',
                      value: _formatDate(context, document.updatedAt),
                      icon: Icons.calendar_today_outlined,
                    ),
                    if (document.owner.trim().isNotEmpty)
                      _CardMetadata(
                        label: 'By',
                        value: document.owner,
                        icon: Icons.person_outline,
                      ),
                  ],
                ),
                if (onRestore != null) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      key: ValueKey(
                        'trash-restore-${document.trashStatusId ?? document.headerId ?? document.id}',
                      ),
                      onPressed: isRestoreLoading ? null : onRestore,
                      icon: isRestoreLoading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.restore),
                      label: const Text('Restore'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showVersions(BuildContext context, List<String> files) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Text(
                  'File versions',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  itemCount: files.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final fileName = files[index];
                    final parsed = parseFileName(fileName);
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _fileTypeIcon(parsed.extension),
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _MiddleEllipsisText(
                                  fileName: fileName,
                                  extension: parsed.extension,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _versionDetails(context, parsed),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          if (index == 0)
                            const Padding(
                              padding: EdgeInsets.only(left: 8),
                              child: _StatusChip(
                                label: 'Latest',
                                color: AppColors.approved,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _versionDetails(BuildContext context, ParsedFileName parsed) {
    final details = <String>[];
    if (parsed.version != null) details.add('Version ${parsed.version}');
    if (parsed.date != null) {
      details.add(
        MaterialLocalizations.of(context).formatShortDate(parsed.date!),
      );
    }
    return details.isEmpty
        ? 'Version details unavailable'
        : details.join(' • ');
  }
}

class _MiddleEllipsisText extends StatelessWidget {
  const _MiddleEllipsisText({
    required this.fileName,
    required this.extension,
    this.style,
  });

  final String fileName;
  final String extension;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (!constraints.hasBoundedWidth || extension.isEmpty) {
        return Text(
          fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      }

      final suffix = '.$extension';
      final base = fileName.toLowerCase().endsWith(suffix.toLowerCase())
          ? fileName.substring(0, fileName.length - suffix.length)
          : fileName;
      final scaler = MediaQuery.textScalerOf(context);

      bool fits(String value) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout(maxWidth: constraints.maxWidth);
        return !painter.didExceedMaxLines &&
            painter.width <= constraints.maxWidth;
      }

      if (fits(fileName)) {
        return Text(fileName, maxLines: 1, style: style);
      }
      var visibleCharacters = base.length;
      var shortened = '…$suffix';
      while (visibleCharacters > 0) {
        shortened = '${base.substring(0, visibleCharacters)}…$suffix';
        if (fits(shortened)) break;
        visibleCharacters--;
      }
      return Text(shortened, maxLines: 1, softWrap: false, style: style);
    },
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Status: $label',
    child: Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _CardMetadata extends StatelessWidget {
  const _CardMetadata({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $value',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: 5),
        Text(
          '$label: $value',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}

List<String> _documentFiles(DocumentModel document) {
  final names = <String>[];
  for (final attachment in document.attachments) {
    final name = _attachmentFileName(attachment);
    if (name != null) names.add(name);
  }
  if (names.isEmpty) names.addAll(document.pendingFileNames);
  final unique = <String, String>{};
  for (final name in names) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) {
      unique.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
    }
  }
  final files = unique.values.toList();
  files.sort((first, second) {
    final firstParsed = parseFileName(first);
    final secondParsed = parseFileName(second);
    final versionOrder = _compareVersions(
      firstParsed.version,
      secondParsed.version,
    );
    if (versionOrder != 0) return -versionOrder;
    final firstDate = firstParsed.date;
    final secondDate = secondParsed.date;
    if (firstDate != null && secondDate != null) {
      return secondDate.compareTo(firstDate);
    }
    if (firstDate != null) return -1;
    if (secondDate != null) return 1;
    return second.compareTo(first);
  });
  return files;
}

String? _attachmentFileName(Map<String, dynamic> attachment) {
  const keys = [
    'fileName',
    'originalFileName',
    'originalName',
    'attachedFileName',
    'documentFileName',
    'attachmentName',
    'displayName',
    'filePath',
    'path',
    'docName',
    'name',
  ];
  for (final key in keys) {
    final value = attachment[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim().split(RegExp(r'[/\\]')).last;
    }
  }
  return null;
}

int _compareVersions(String? first, String? second) {
  if (first == null && second == null) return 0;
  if (first == null) return -1;
  if (second == null) return 1;
  final firstParts = RegExp(
    r'\d+',
  ).allMatches(first).map((match) => int.parse(match.group(0)!)).toList();
  final secondParts = RegExp(
    r'\d+',
  ).allMatches(second).map((match) => int.parse(match.group(0)!)).toList();
  for (
    var index = 0;
    index < firstParts.length || index < secondParts.length;
    index++
  ) {
    final firstValue = index < firstParts.length ? firstParts[index] : 0;
    final secondValue = index < secondParts.length ? secondParts[index] : 0;
    final comparison = firstValue.compareTo(secondValue);
    if (comparison != 0) return comparison;
  }
  return 0;
}

IconData _fileTypeIcon(String value) => switch (value.toLowerCase()) {
  'pdf' => Icons.picture_as_pdf_outlined,
  'xls' || 'xlsx' || 'xlsm' || 'csv' => Icons.table_chart_outlined,
  'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' => Icons.image_outlined,
  'doc' || 'docx' || 'odt' => Icons.description_outlined,
  _ => Icons.insert_drive_file_outlined,
};

String _formatDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatShortDate(date.toLocal());

String _statusLabel(DocumentStatus status) => switch (status) {
  DocumentStatus.pending => 'Pending',
  DocumentStatus.approved => 'Approved',
  DocumentStatus.rejected => 'Rejected',
  DocumentStatus.trash => 'Trash',
  DocumentStatus.shared => 'Shared',
};
