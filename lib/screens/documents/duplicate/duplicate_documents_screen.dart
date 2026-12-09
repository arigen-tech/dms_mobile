import 'package:flutter/material.dart';

import '../../../models/dashboard_model.dart';
import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/page_header.dart';
import '../../settings/notification_screen.dart';
import '../compare/compare_documents_screen.dart';

enum _DuplicateAction { compare, delete }

class DuplicateDocumentsScreen extends StatefulWidget {
  const DuplicateDocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
  });

  final UserModel user;
  final ApiService? apiService;

  @override
  State<DuplicateDocumentsScreen> createState() =>
      _DuplicateDocumentsScreenState();
}

class _DuplicateDocumentsScreenState extends State<DuplicateDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  List<DocumentModel> _documents = const [];
  List<AppNotification> _notifications = const [];
  DashboardCounts? _counts;
  UserModel? _activeUser;
  final Set<String> _selectedIds = {};
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadDuplicates();
  }

  @override
  void didUpdateWidget(covariant DuplicateDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadDuplicates();
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadDuplicates() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final results = await Future.wait<dynamic>([
        _apiService.getDashboardCounts(user: activeUser),
        _apiService.getNotifications(user: activeUser),
        _apiService.getDuplicateDocuments(user: activeUser),
      ]);
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _counts = results[0] as DashboardCounts;
        _notifications = results[1] as List<AppNotification>;
        _documents = results[2] as List<DocumentModel>;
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

  Future<void> _chooseDuplicateToCompare(DocumentModel group) async {
    if (group.duplicateFiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This group has no duplicate files.')),
      );
      return;
    }
    final selectedDuplicate = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Compare with original'),
        content: SizedBox(
          width: 420,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: group.duplicateFiles.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final duplicate = group.duplicateFiles[index];
              return ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: Text(
                  _duplicateText(duplicate, const [
                        'duplicateFileName',
                        'fileName',
                        'name',
                      ]) ??
                      'Duplicate file',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(context, duplicate),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (selectedDuplicate == null || !mounted) return;

    final original = _comparisonEntry(
      id: group.id,
      name: group.title,
      path: group.originalFilePath,
    );
    final duplicate = _comparisonEntry(
      id: _duplicateText(selectedDuplicate, const ['duplicateId', 'id']),
      name:
          _duplicateText(selectedDuplicate, const [
            'duplicateFileName',
            'fileName',
            'name',
          ]) ??
          'Duplicate file',
      path: _duplicateText(selectedDuplicate, const [
        'duplicateFilePath',
        'filePath',
        'path',
      ]),
    );
    if (original == null || duplicate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The selected files do not contain valid IDs.'),
        ),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CompareDocumentsScreen(
          user: widget.user,
          apiService: _apiService,
          initialComparisonPair: [original, duplicate],
        ),
      ),
    );
  }

  Map<String, dynamic>? _comparisonEntry({
    required String? id,
    required String name,
    required String? path,
  }) {
    final normalizedId = id?.trim();
    if (normalizedId == null || int.tryParse(normalizedId) == null) {
      return null;
    }
    return {'id': normalizedId, 'fileName': name, 'filePath': path};
  }

  String? _duplicateText(
    Map<String, dynamic> duplicate,
    Iterable<String> keys,
  ) {
    for (final key in keys) {
      final value = duplicate[key];
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
    }
    return null;
  }

  Future<void> _showActions(DocumentModel group) async {
    final action = await showModalBottomSheet<_DuplicateAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.compare_arrows),
              title: const Text('Compare'),
              onTap: () => Navigator.pop(context, _DuplicateAction.compare),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete'),
              onTap: () => Navigator.pop(context, _DuplicateAction.delete),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Cancel'),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _DuplicateAction.compare:
        await _chooseDuplicateToCompare(group);
        break;
      case _DuplicateAction.delete:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Delete is not connected yet.')),
        );
        break;
      case null:
        break;
    }
  }

  int get _unreadNotificationCount =>
      _notifications.where((notification) => !notification.isRead).length;

  Future<void> _exportReport() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Duplicate report export is not connected yet.'),
      ),
    );
  }

  Widget _selectedActions() => Container(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFE7F4FF),
      borderRadius: BorderRadius.circular(14),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 520;
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _compareSelected,
              icon: const Icon(Icons.compare_arrows),
              label: const Text('Compare selected'),
            ),
            TextButton.icon(
              onPressed: () => setState(_selectedIds.clear),
              icon: const Icon(Icons.close_rounded),
              label: const Text('Clear'),
            ),
          ],
        );
        return narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_selectedIds.length} file(s) selected',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  actions,
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selectedIds.length} file(s) selected',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  actions,
                ],
              );
      },
    ),
  );

  Future<void> _compareSelected() async {
    final pair = _documents
        .expand(
          (group) => group.duplicateFiles.where(
            (duplicate) => _selectedIds.contains(
              _duplicateText(duplicate, const ['duplicateId', 'id']) ??
                  duplicate.hashCode.toString(),
            ),
          ),
        )
        .take(2)
        .toList(growable: false);
    if (pair.length != 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select two duplicate files to compare.')),
      );
      return;
    }
  }

  Widget _groupCard(BuildContext context, DocumentModel group) {
    final selectedDuplicateCount = group.duplicateFiles
        .where(
          (duplicate) => _selectedIds.contains(
            _duplicateText(duplicate, const ['duplicateId', 'id']) ??
                duplicate.hashCode.toString(),
          ),
        )
        .length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showActions(group),
        child: ExpansionTile(
          leading: const Icon(Icons.folder_open, color: Colors.green),
          title: InkWell(
            onTap: () => _showActions(group),
            child: Text(
              group.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          subtitle: Text(
            '${group.duplicateFiles.length} duplicate'
            '${group.duplicateFiles.length == 1 ? '' : 's'}'
            ' • ID ${group.id}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value:
                    selectedDuplicateCount == group.duplicateFiles.length &&
                    group.duplicateFiles.isNotEmpty,
                tristate:
                    selectedDuplicateCount > 0 &&
                    selectedDuplicateCount < group.duplicateFiles.length,
                onChanged: (value) => setState(() {
                  for (final duplicate in group.duplicateFiles) {
                    final id =
                        _duplicateText(duplicate, const [
                          'duplicateId',
                          'id',
                        ]) ??
                        duplicate.hashCode.toString();
                    if (value == true) {
                      _selectedIds.add(id);
                    } else {
                      _selectedIds.remove(id);
                    }
                  }
                }),
              ),
            ],
          ),
          children: group.duplicateFiles
              .map((duplicate) => _duplicateTile(group, duplicate))
              .toList(growable: false),
        ),
      ),
    );
  }

  Widget _duplicateTile(DocumentModel group, Map<String, dynamic> duplicate) {
    final id =
        _duplicateText(duplicate, const ['duplicateId', 'id']) ??
        duplicate.hashCode.toString();
    final name =
        _duplicateText(duplicate, const [
          'duplicateFileName',
          'fileName',
          'name',
        ]) ??
        'Duplicate file';
    final version = _duplicateText(duplicate, const [
      'version',
      'documentVersion',
    ]);
    return ListTile(
      leading: Checkbox(
        value: _selectedIds.contains(id),
        onChanged: (value) => setState(() {
          if (value == true) {
            _selectedIds.add(id);
          } else {
            _selectedIds.remove(id);
          }
        }),
      ),
      title: Text(name),
      subtitle: version == null ? null : Text('Version $version'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Download',
            onPressed: null,
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: 'Compare',
            onPressed: () => _chooseDuplicateToCompare(group),
            icon: const Icon(Icons.compare_arrows),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: null,
            icon: const Icon(Icons.delete_outline, color: Colors.red),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final groups = _documents
        .where((group) {
          if (query.isEmpty) return true;
          final searchableText = [
            group.id,
            group.headerId,
            group.title,
            group.subject,
            group.category,
            group.branch,
            group.department,
            group.owner,
            group.fileType,
            group.size,
            group.status.name,
            group.attachmentCount,
            group.updatedAt.toIso8601String(),
            group.originalFilePath,
            ...group.documentDetailIds,
            ...group.pendingFileNames,
            ...group.attachments.expand(
              (attachment) => attachment.entries.map(
                (entry) => '${entry.key} ${entry.value}',
              ),
            ),
            ...group.duplicateFiles.expand(
              (duplicate) => duplicate.entries.map(
                (entry) => '${entry.key} ${entry.value}',
              ),
            ),
          ].join(' ').toLowerCase();
          return searchableText.contains(query);
        })
        .toList(growable: false);
    final duplicateCount =
        _counts?.count('duplicate') ??
        _documents.fold<int>(
          0,
          (count, group) => count + group.duplicateFiles.length,
        );

    return Scaffold(
      appBar: DmsAppBar(
        title: 'Duplicate File',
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
          IconButton(
            tooltip: 'Refresh duplicate files',
            onPressed: _isLoading ? null : _loadDuplicates,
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
                      onPressed: _loadDuplicates,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: PageHeader(
                    title: 'Duplicate files',
                    subtitle:
                        'Review duplicate groups and compare matching files safely.',
                    icon: Icons.copy_all_outlined,
                    trailing: CountBadge(
                      label: 'DUPLICATES',
                      value: '$duplicateCount',
                      color: const Color(0xFFD98A00),
                    ),
                    compact: true,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final search = FilledButton.icon(
                        key: const ValueKey('duplicate-search'),
                        onPressed: _isLoading ? null : _loadDuplicates,
                        icon: const Icon(Icons.search),
                        label: const Text('Search'),
                      );
                      final searchField = TextField(
                        key: const ValueKey('duplicate-search-field'),
                        controller: _searchController,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                        decoration: const InputDecoration(
                          hintText: 'Search files',
                          prefixIcon: Icon(Icons.search),
                        ),
                      );
                      if (constraints.maxWidth < 700) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            searchField,
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                search,
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: _exportReport,
                                  icon: const Icon(
                                    Icons.file_download_outlined,
                                  ),
                                  label: const Text('Export report'),
                                ),
                              ],
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: searchField),
                          const SizedBox(width: 10),
                          search,
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: _exportReport,
                            icon: const Icon(Icons.file_download_outlined),
                            label: const Text('Export report'),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                if (_selectedIds.isNotEmpty) _selectedActions(),
                Expanded(
                  child: groups.isEmpty
                      ? const Center(child: Text('No duplicate files found.'))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                          itemCount: groups.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) =>
                              _groupCard(context, groups[index]),
                        ),
                ),
              ],
            ),
    );
  }
}
