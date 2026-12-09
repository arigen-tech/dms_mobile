import 'package:flutter/material.dart';
import 'dart:typed_data';

import '../../../core/constants/app_colors.dart';
import '../../../models/dashboard_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../widgets/common/app_segmented_button.dart';
import '../../../widgets/common/dms_app_bar.dart';
import 'comparison_result_dialog.dart';

class CompareDocumentsScreen extends StatefulWidget {
  const CompareDocumentsScreen({
    super.key,
    required this.user,
    this.apiService,
    this.initialComparisonPair,
  });

  final UserModel user;
  final ApiService? apiService;
  final List<Map<String, dynamic>>? initialComparisonPair;

  @override
  State<CompareDocumentsScreen> createState() => _CompareDocumentsScreenState();
}

class _CompareDocumentsScreenState extends State<CompareDocumentsScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  final _firstSearchController = TextEditingController();
  final _secondSearchController = TextEditingController();
  UserModel? _activeUser;
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _documents = const [];
  List<AppNotification> _notifications = const [];
  DashboardCounts? _counts;
  List<Map<String, dynamic>> _firstSearchResults = const [];
  List<Map<String, dynamic>> _secondSearchResults = const [];
  bool _firstSearchCompleted = false;
  bool _secondSearchCompleted = false;
  Map<String, dynamic>? _firstFile;
  Map<String, dynamic>? _secondFile;
  List<Map<String, dynamic>> _firstSelection = const [];
  List<Map<String, dynamic>> _secondSelection = const [];
  String? _firstCategory;
  String? _secondCategory;
  String? _error;
  bool _isLoading = true;
  bool _isSearchingFirst = false;
  bool _isSearchingSecond = false;
  bool _isComparing = false;
  bool _compareSameFile = false;
  bool _initialComparisonStarted = false;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _loadCompareData();
  }

  @override
  void didUpdateWidget(covariant CompareDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) {
      _initialComparisonStarted = false;
      _loadCompareData();
    }
  }

  @override
  void dispose() {
    _firstSearchController.dispose();
    _secondSearchController.dispose();
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadCompareData() async {
    final user = widget.user;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final activeUser = await _apiService.getActiveRole(user: user);
      final results = await Future.wait<dynamic>([
        _apiService.getDashboardCounts(user: activeUser),
        _apiService.getActiveCategories(user: activeUser),
        _apiService.getAllDocumentsForCompare(user: activeUser),
        _apiService.getNotifications(user: activeUser),
      ]);
      if (!mounted || user != widget.user) return;
      setState(() {
        _activeUser = activeUser;
        _counts = results[0] as DashboardCounts;
        _categories = results[1] as List<Map<String, dynamic>>;
        _documents = results[2] as List<Map<String, dynamic>>;
        _notifications = results[3] as List<AppNotification>;
        _firstSearchResults = const [];
        _secondSearchResults = const [];
        _firstSearchCompleted = false;
        _secondSearchCompleted = false;
        _firstFile = null;
        _secondFile = null;
        final initialPair = widget.initialComparisonPair;
        if (initialPair != null && initialPair.length == 2) {
          _compareSameFile = false;
          _firstSelection = [initialPair[0]];
          _secondSelection = [initialPair[1]];
        } else {
          _firstSelection = const [];
          _secondSelection = const [];
        }
        _isLoading = false;
      });
      final initialPair = widget.initialComparisonPair;
      if (!_initialComparisonStarted &&
          initialPair != null &&
          initialPair.length == 2) {
        _initialComparisonStarted = true;
        await _compare();
      }
    } on ApiException catch (error) {
      if (!mounted || user != widget.user) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _searchFile({required bool first}) async {
    final controller = first ? _firstSearchController : _secondSearchController;
    final query = controller.text.trim();
    if (query.isEmpty) {
      _showMessage('Enter a file name or ID.');
      return;
    }
    setState(() {
      if (first) {
        _isSearchingFirst = true;
        _firstFile = null;
        _firstSelection = const [];
        _firstSearchResults = const [];
        _firstSearchCompleted = false;
      } else {
        _isSearchingSecond = true;
        _secondFile = null;
        _secondSelection = const [];
        _secondSearchResults = const [];
        _secondSearchCompleted = false;
      }
    });
    try {
      final response = await _apiService.getComparisonFile(
        user: _activeUser ?? widget.user,
        fileIdentifier: query,
      );
      if (!mounted) return;
      if (controller.text.trim() != query) return;
      setState(() {
        if (first) {
          _firstSearchResults = _fileRowsFrom(response);
          _firstSearchCompleted = true;
          _isSearchingFirst = false;
        } else {
          _secondSearchResults = _fileRowsFrom(response);
          _secondSearchCompleted = true;
          _isSearchingSecond = false;
        }
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      if (controller.text.trim() != query) return;
      setState(() {
        if (first) {
          _isSearchingFirst = false;
        } else {
          _isSearchingSecond = false;
        }
      });
      _showMessage(error.message);
    }
  }

  bool _matchesFileQuery(Map<String, dynamic> file, String query) {
    final searchableValues = <String>[];
    void collect(dynamic value) {
      if (value is Map<String, dynamic>) {
        for (final entry in value.entries) {
          collect(entry.value);
        }
      } else if (value is List) {
        for (final item in value) {
          collect(item);
        }
      } else if (value != null) {
        searchableValues.add(value.toString());
      }
    }

    collect(file);
    return searchableValues.join(' ').toLowerCase().contains(query);
  }

  List<Map<String, dynamic>> _fileRowsFrom(dynamic value) {
    if (value is List) {
      return value.whereType<Map<String, dynamic>>().toList(growable: false);
    }
    if (value is! Map<String, dynamic>) return const [];
    if (_text(value, const ['fileNo', 'fileNumber']) != null) return [value];
    for (final key in const [
      'response',
      'data',
      'content',
      'items',
      'results',
      'result',
      'payload',
      'file',
      'fileData',
      'fileInfo',
      'document',
      'documentData',
    ]) {
      final nested = _mapValue(value, key);
      if (nested is List) {
        final rows = nested.whereType<Map<String, dynamic>>().toList(
          growable: false,
        );
        if (rows.isNotEmpty) return rows;
      }
      if (nested is Map<String, dynamic>) {
        final rows = _fileRowsFrom(nested);
        if (rows.isNotEmpty) return rows;
      }
    }
    if (_entryId(value) != null) return [value];
    for (final nested in value.values) {
      if (nested is Map<String, dynamic> || nested is List) {
        final rows = _fileRowsFrom(nested);
        if (rows.isNotEmpty) return rows;
      }
    }
    return const [];
  }

  List<Map<String, dynamic>> _documentsForFile(Map<String, dynamic> file) {
    for (final key in const [
      'documents',
      'documentDetails',
      'documentVersionList',
      'documentVersions',
      'documentVersionDetails',
      'documentList',
      'docDetails',
      'files',
      'fileList',
      'fileDetails',
      'fileVersionList',
      'fileAttachmentList',
      'documentFiles',
      'documentFileList',
      'documentHeaderFiles',
      'documentHeaderAttachments',
      'uploadedDocumentList',
      'uploadedFileList',
      'attachedFiles',
      'attachedFileList',
      'attachmentList',
      'attachments',
      'versions',
    ]) {
      final nested = _mapValue(file, key);
      if (nested is List) {
        final documents = nested.whereType<Map<String, dynamic>>().toList(
          growable: false,
        );
        if (documents.isNotEmpty) return documents;
      }
      if (nested is Map<String, dynamic>) return [nested];
    }

    final identifiers = [
      _text(file, const ['fileId', 'fileNo', 'fileNumber', 'id', 'documentId']),
      _text(file, const ['fileName', 'name', 'title']),
    ].whereType<String>().toSet();
    final related = _documents
        .where((document) {
          final values = [
            _text(document, const [
              'parentFileId',
              'fileId',
              'fileNo',
              'fileNumber',
              'documentHeaderId',
              'documentId',
              'fileName',
            ]),
          ].whereType<String>();
          return values.any(identifiers.contains);
        })
        .toList(growable: false);
    if (related.isNotEmpty) return related;
    return _imagePath(file) == null ? const [] : [file];
  }

  List<Map<String, dynamic>> _choices({
    required bool first,
    required String? categoryKey,
  }) {
    final file = first ? _firstFile : _secondFile;
    if (file == null) return const [];
    final source = _documentsForFile(file);
    return source
        .where(
          (document) =>
              categoryKey == null || _matchesCategory(document, categoryKey),
        )
        .toList(growable: false);
  }

  bool _matchesCategory(Map<String, dynamic> document, String categoryKey) {
    final values = [
      _text(document, const ['categoryId', 'categoryID', 'categoryCode']),
      _text(document, const ['categoryName', 'category']),
    ].whereType<String>().toSet();
    final category = document['category'];
    if (category is Map<String, dynamic>) {
      values.addAll(
        [
          _text(category, const ['id', 'categoryId', 'code']),
          _text(category, const ['name', 'categoryName']),
        ].whereType<String>(),
      );
    }
    return values.contains(categoryKey);
  }

  String? _categoryKey(Map<String, dynamic> category) =>
      _text(category, const ['id', 'categoryId', 'categoryID', 'code']) ??
      _text(category, const ['name', 'categoryName']);

  String _categoryLabel(Map<String, dynamic> category) =>
      _text(category, const ['categoryName', 'name', 'category']) ??
      _categoryKey(category) ??
      'Category';

  String? _entryId(Map<String, dynamic> entry) {
    const identifiers = [
      'fileId',
      'documentId',
      'documentDetailId',
      'documentDetailsId',
      'detailsId',
      'documentFileId',
      'documentVersionId',
      'fileDetailId',
      'fileDetailsId',
      'attachmentId',
      'attachedFileId',
      'docId',
      'documentHeaderId',
      'id',
    ];
    final directId = _text(entry, identifiers);
    if (directId != null) return directId;

    for (final key in const [
      'document',
      'documentDetail',
      'documentDetails',
      'documentFile',
      'documentFiles',
      'fileDetail',
      'fileDetails',
      'attachment',
      'attachments',
    ]) {
      final nested = _mapValue(entry, key);
      if (nested is Map<String, dynamic>) {
        final id = _text(nested, identifiers);
        if (id != null) return id;
      } else if (nested is List) {
        for (final item in nested.whereType<Map<String, dynamic>>()) {
          final id = _text(item, identifiers);
          if (id != null) return id;
        }
      }
    }
    return null;
  }

  String _entryLabel(Map<String, dynamic> entry) =>
      _text(entry, const [
        'fileName',
        'docName',
        'documentName',
        'title',
        'name',
        'fileNo',
        'fileNumber',
      ]) ??
      _entryId(entry) ??
      'Unnamed file';

  Widget _scrollableFileName(String fileName, {TextStyle? style}) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text(fileName, maxLines: 1, softWrap: false, style: style),
      );

  int? _selectedFileIndex(Map<String, dynamic>? selectedFile) {
    if (selectedFile == null) return null;
    for (var index = 0; index < _documents.length; index++) {
      final file = _documents[index];
      if (identical(file, selectedFile)) return index;
      final fileId = _entryId(file);
      if (fileId != null && fileId == _entryId(selectedFile)) return index;
    }
    return null;
  }

  Future<void> _selectFile({
    required bool first,
    required Map<String, dynamic> file,
    bool fetchDetails = false,
  }) async {
    (first ? _firstSearchController : _secondSearchController).clear();
    if (!fetchDetails) {
      setState(() {
        if (first) {
          _firstFile = file;
          _firstSearchResults = const [];
          _firstSearchCompleted = false;
          _firstSelection = const [];
        } else {
          _secondFile = file;
          _secondSearchResults = const [];
          _secondSearchCompleted = false;
          _secondSelection = const [];
        }
      });
      return;
    }

    final identifier =
        _text(file, const ['fileNo', 'fileNumber', 'documentFileNo']) ??
        _entryLabel(file);
    setState(() {
      if (first) {
        _isSearchingFirst = true;
        _firstSearchResults = const [];
        _firstSearchCompleted = false;
        _firstFile = null;
        _firstSelection = const [];
      } else {
        _isSearchingSecond = true;
        _secondSearchResults = const [];
        _secondSearchCompleted = false;
        _secondFile = null;
        _secondSelection = const [];
      }
    });
    try {
      final response = await _apiService.getComparisonFile(
        user: _activeUser ?? widget.user,
        fileIdentifier: identifier,
      );
      final files = _fileRowsFrom(response);
      if (files.isEmpty) {
        throw const ApiException('No documents were returned for this file.');
      }
      if (!mounted) return;
      setState(() {
        if (first) {
          _firstFile = files.first;
          _isSearchingFirst = false;
        } else {
          _secondFile = files.first;
          _isSearchingSecond = false;
        }
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        if (first) {
          _isSearchingFirst = false;
        } else {
          _isSearchingSecond = false;
        }
      });
      _showMessage(error.message);
    }
  }

  Widget? _fileSubtitle(Map<String, dynamic> file) {
    final description = _text(file, const [
      'description',
      'fileDescription',
      'type',
    ]);
    return description == null ? null : Text(description);
  }

  String? _text(Map<String, dynamic> values, Iterable<String> keys) {
    for (final key in keys) {
      final target = _normalize(key);
      for (final entry in values.entries) {
        if (_normalize(entry.key) != target || entry.value == null) continue;
        final value = entry.value;
        if (value is String || value is num) {
          final text = value.toString().trim();
          if (text.isNotEmpty) return text;
        }
        if (value is Map<String, dynamic>) {
          final nested = value['name'] ?? value['categoryName'] ?? value['id'];
          if (nested != null && nested.toString().trim().isNotEmpty) {
            return nested.toString().trim();
          }
        }
      }
    }
    return null;
  }

  dynamic _mapValue(Map<String, dynamic> values, String key) {
    final target = _normalize(key);
    for (final entry in values.entries) {
      if (_normalize(entry.key) == target) return entry.value;
    }
    return null;
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  String? _imagePath(Map<String, dynamic> entry) {
    final direct = _text(entry, const [
      'path',
      'filePath',
      'documentPath',
      'fileUrl',
    ]);
    if (direct != null) return direct;
    for (final key in const [
      'documentDetails',
      'attachments',
      'files',
      'documentFiles',
    ]) {
      final nested = entry[key];
      if (nested is List) {
        for (final item in nested.whereType<Map<String, dynamic>>()) {
          final path = _imagePath(item);
          if (path != null) return path;
        }
      }
      if (nested is Map<String, dynamic>) {
        final path = _imagePath(nested);
        if (path != null) return path;
      }
    }
    return null;
  }

  void _setComparisonMode(bool sameFile) {
    if (_compareSameFile == sameFile) return;
    setState(() {
      _compareSameFile = sameFile;
      _firstSearchResults = const [];
      _secondSearchResults = const [];
      _firstSearchCompleted = false;
      _secondSearchCompleted = false;
      _firstFile = null;
      _secondFile = null;
      _firstSelection = const [];
      _secondSelection = const [];
      _firstCategory = null;
      _secondCategory = null;
    });
    _firstSearchController.clear();
    _secondSearchController.clear();
  }

  void _toggleDocument({
    required bool first,
    required Map<String, dynamic> document,
    required bool selected,
  }) {
    final current = first ? _firstSelection : _secondSelection;
    final id = _entryId(document);
    if (id == null) return;

    if (_compareSameFile) {
      if (selected && current.length >= 2) {
        _showMessage('Select only two images from the same file.');
        return;
      }
      final updated = [...current];
      if (selected) {
        if (!updated.any((entry) => _entryId(entry) == id)) {
          updated.add(document);
        }
      } else {
        updated.removeWhere((entry) => _entryId(entry) == id);
      }
      setState(() {
        if (first) {
          _firstSelection = updated;
        } else {
          _secondSelection = updated;
        }
      });
      return;
    }

    setState(() {
      final updated = selected ? [document] : <Map<String, dynamic>>[];
      if (first) {
        _firstSelection = updated;
      } else {
        _secondSelection = updated;
      }
    });
  }

  Future<void> _compare() async {
    late final List<Map<String, dynamic>> selections;
    if (_compareSameFile) {
      if (_firstSelection.length != 2) {
        _showMessage('Select two images inside the same file to compare.');
        return;
      }
      selections = _firstSelection;
    } else {
      if (_firstSelection.length != 1 || _secondSelection.length != 1) {
        _showMessage('Select one document in each file to compare.');
        return;
      }
      selections = [..._firstSelection, ..._secondSelection];
    }
    final first = selections[0];
    final second = selections[1];
    final firstId = _entryId(first);
    final secondId = _entryId(second);
    if (firstId == null || secondId == null) {
      _showMessage('The selected files do not contain valid IDs.');
      return;
    }
    if (firstId == secondId) {
      _showMessage('Select two different files to compare.');
      return;
    }

    setState(() => _isComparing = true);
    try {
      final response = await _apiService.compareDocuments(
        user: _activeUser ?? widget.user,
        firstFileId: firstId,
        secondFileId: secondId,
      );
      final firstPath =
          _imagePath(first) ??
          _responsePath(response, const [
            'firstFilePath',
            'firstImagePath',
            'firstDocumentPath',
            'image1Path',
          ]);
      final secondPath =
          _imagePath(second) ??
          _responsePath(response, const [
            'secondFilePath',
            'secondImagePath',
            'secondDocumentPath',
            'image2Path',
          ]);
      final images = await Future.wait<_ComparisonImage?>([
        _loadComparisonImage(firstPath),
        _loadComparisonImage(secondPath),
      ]);
      if (!mounted) return;
      setState(() => _isComparing = false);
      await showDialog<void>(
        context: context,
        builder: (context) => ComparisonResultDialog(
          firstName: _entryLabel(first),
          secondName: _entryLabel(second),
          response: response,
          firstImage: images[0]?.bytes,
          secondImage: images[1]?.bytes,
          firstImageError: images[0]?.error,
          secondImageError: images[1]?.error,
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _isComparing = false);
      _showMessage(error.message);
    }
  }

  String? _responsePath(dynamic response, Iterable<String> keys) {
    if (response is Map<String, dynamic>) {
      final value = _text(response, keys);
      if (value != null) return value;
      for (final nested in response.values) {
        final found = _responsePath(nested, keys);
        if (found != null) return found;
      }
    } else if (response is List) {
      for (final nested in response) {
        final found = _responsePath(nested, keys);
        if (found != null) return found;
      }
    }
    return null;
  }

  Future<_ComparisonImage?> _loadComparisonImage(String? path) async {
    if (path == null || path.trim().isEmpty) {
      return const _ComparisonImage(
        error: 'The comparison response did not include an image path.',
      );
    }
    try {
      final bytes = await _apiService.getDocumentAttachment(
        user: _activeUser ?? widget.user,
        filePath: path,
      );
      return _ComparisonImage(bytes: bytes);
    } on ApiException catch (error) {
      return _ComparisonImage(error: error.message);
    }
  }

  int? get _dashboardDocumentCount {
    final counts = _counts;
    if (counts == null) return null;
    for (final field in const [
      'totalDocuments',
      'totalDocument',
      'totalDocumentsById',
      'totalDocumentsByBranch',
      'totalDocumentsByDepartmentId',
    ]) {
      final value = counts.count(field);
      if (value != null) return value;
    }
    return null;
  }

  Widget _compareHeader(double width) {
    final compact = width < 600;
    final stacked = width < 320;
    final documentCount = _dashboardDocumentCount;
    final iconSize = compact ? 48.0 : 76.0;
    final icon = Container(
      width: iconSize,
      height: iconSize,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(compact ? 14 : 20),
      ),
      child: Icon(
        Icons.compare_arrows_rounded,
        color: Colors.white,
        size: compact ? 24 : 34,
      ),
    );
    final title = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compare files',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Select one or two files to compare their document content.',
            maxLines: compact ? 3 : 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.white.withValues(alpha: .82),
              height: 1.25,
            ),
          ),
        ],
      ),
    );
    final badge = documentCount == null
        ? null
        : Container(
            key: const ValueKey('compare-document-count'),
            width: compact ? 120 : 154,
            height: compact ? 62 : 102,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              border: Border.all(color: Colors.white.withValues(alpha: .18)),
              borderRadius: BorderRadius.circular(compact ? 12 : 16),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$documentCount',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 24 : 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'DOCUMENTS',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .88),
                    fontSize: compact ? 12 : 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          );
    final horizontalGap = compact ? 12.0 : 20.0;
    final content = stacked && badge != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  icon,
                  SizedBox(width: horizontalGap),
                  title,
                ],
              ),
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: badge),
            ],
          )
        : Row(
            children: [
              icon,
              SizedBox(width: horizontalGap),
              title,
              if (badge != null) ...[SizedBox(width: compact ? 8 : 20), badge],
            ],
          );
    return Container(
      key: const ValueKey('compare-header'),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 36,
        vertical: compact ? 16 : 36,
      ),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .12)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: .12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: content,
    );
  }

  int get _unreadNotificationCount =>
      _notifications.where((item) => !item.isRead).length;

  void _showNotifications() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notifications'),
        content: _notifications.isEmpty
            ? const Text('No notifications')
            : SizedBox(
                width: 420,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _notifications.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final notification = _notifications[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        notification.isRead
                            ? Icons.notifications_none
                            : Icons.notifications_active_outlined,
                      ),
                      title: Text(notification.title),
                      subtitle: Text(notification.message),
                    );
                  },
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
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: DmsAppBar(
      title: 'File Compare',
      toolbarHeight: 72,
      titleMaxLines: 2,
      actions: [
        IconButton(
          tooltip: 'Notifications ($_unreadNotificationCount unread)',
          onPressed: _showNotifications,
          icon: Badge(
            isLabelVisible: _unreadNotificationCount > 0,
            label: Text('$_unreadNotificationCount'),
            child: const Icon(Icons.notifications_outlined),
          ),
        ),
        IconButton(
          tooltip: 'Refresh compare data',
          onPressed: _isLoading || _isComparing ? null : _loadCompareData,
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
                    onPressed: _loadCompareData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              final firstPanel = _buildPanel(first: true);
              final secondPanel = _buildPanel(first: false);
              final horizontalPadding = constraints.maxWidth >= 600
                  ? 24.0
                  : 16.0;
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  16,
                  horizontalPadding,
                  28,
                ),
                children: [
                  _compareHeader(constraints.maxWidth - horizontalPadding * 2),
                  const SizedBox(height: 14),
                  Center(
                    child: AppSegmentedButton<bool>(
                      key: const ValueKey('comparison-mode-toggle'),
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Same file'),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Different files'),
                        ),
                      ],
                      selected: {_compareSameFile},
                      onSelectionChanged: (selection) =>
                          _setComparisonMode(selection.single),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_compareSameFile)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: firstPanel,
                      ),
                    )
                  else if (constraints.maxWidth >= 900)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: firstPanel),
                        const SizedBox(width: 16),
                        Expanded(child: secondPanel),
                      ],
                    )
                  else ...[
                    firstPanel,
                    const SizedBox(height: 16),
                    secondPanel,
                  ],
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton.icon(
                      onPressed: _isComparing ? null : _compare,
                      icon: _isComparing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.compare_arrows),
                      label: const Text('Compare Files'),
                    ),
                  ),
                ],
              );
            },
          ),
  );

  Widget _buildPanel({required bool first}) {
    final title = _compareSameFile
        ? 'Same File'
        : first
        ? 'First File'
        : 'Second File';
    final categoryKey = first ? _firstCategory : _secondCategory;
    final controller = first ? _firstSearchController : _secondSearchController;
    final selectedFile = first ? _firstFile : _secondFile;
    final selectedDocuments = first ? _firstSelection : _secondSelection;
    final searching = first ? _isSearchingFirst : _isSearchingSecond;
    final searchCompleted = first
        ? _firstSearchCompleted
        : _secondSearchCompleted;
    final searchResults = first ? _firstSearchResults : _secondSearchResults;
    final choices = _choices(first: first, categoryKey: categoryKey);
    final query = controller.text.trim().toLowerCase();
    final localSearchResults = query.isEmpty
        ? const <Map<String, dynamic>>[]
        : _documents
              .where((file) => _matchesFileQuery(file, query))
              .toList(growable: false);
    final visibleSearchResults = <Map<String, dynamic>>[
      ...localSearchResults,
      ...searchResults.where(
        (result) =>
            !_documents.any((document) => identical(document, result)) &&
            (query.isEmpty || _matchesFileQuery(result, query)),
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: ValueKey(
                      first ? 'first-file-search' : 'second-file-search',
                    ),
                    controller: controller,
                    onChanged: (_) {
                      setState(() {
                        if (first) {
                          _firstFile = null;
                          _firstSelection = const [];
                          _firstSearchResults = const [];
                          _firstSearchCompleted = false;
                          _isSearchingFirst = false;
                        } else {
                          _secondFile = null;
                          _secondSelection = const [];
                          _secondSearchResults = const [];
                          _secondSearchCompleted = false;
                          _isSearchingSecond = false;
                        }
                      });
                    },
                    onSubmitted: (_) => _searchFile(first: first),
                    decoration: InputDecoration(
                      labelText: 'Select File',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        key: ValueKey(
                          first ? 'search-first-file' : 'search-second-file',
                        ),
                        tooltip: 'Search file',
                        onPressed: searching
                            ? null
                            : () => _searchFile(first: first),
                        icon: searching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.arrow_forward),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: ValueKey(
                '${first ? 'first' : 'second'}-file-dropdown-${_selectedFileIndex(selectedFile) ?? 'none'}',
              ),
              initialValue: _selectedFileIndex(selectedFile),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Choose a file'),
              hint: const Text('Select a file'),
              items: [
                for (var index = 0; index < _documents.length; index++)
                  if (query.isEmpty ||
                      _matchesFileQuery(_documents[index], query))
                    DropdownMenuItem<int>(
                      value: index,
                      child: _scrollableFileName(
                        _entryLabel(_documents[index]),
                      ),
                    ),
              ],
              onChanged: (index) {
                if (index != null) {
                  _selectFile(
                    first: first,
                    file: _documents[index],
                    fetchDetails: true,
                  );
                }
              },
            ),
            if (query.isNotEmpty &&
                localSearchResults.isEmpty &&
                !searching &&
                !searchCompleted)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No matching files found.'),
              ),
            if (searching)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (visibleSearchResults.isNotEmpty)
              Container(
                key: ValueKey(
                  first ? 'first-file-results' : 'second-file-results',
                ),
                constraints: const BoxConstraints(maxHeight: 160),
                margin: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: visibleSearchResults.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final file = visibleSearchResults[index];
                    return ListTile(
                      key: ValueKey(
                        '${first ? 'first' : 'second'}-file-result-$index',
                      ),
                      dense: true,
                      title: _scrollableFileName(_entryLabel(file)),
                      subtitle: _fileSubtitle(file),
                      onTap: () => _selectFile(first: first, file: file),
                    );
                  },
                ),
              )
            else if (searchCompleted && query.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No matching files found.'),
              ),
            if (selectedFile != null)
              Card(
                key: ValueKey(
                  first ? 'first-selected-file' : 'second-selected-file',
                ),
                color: Theme.of(context).colorScheme.primaryContainer,
                child: ListTile(
                  dense: true,
                  title: _scrollableFileName(_entryLabel(selectedFile)),
                  subtitle: _fileSubtitle(selectedFile),
                  trailing: IconButton(
                    tooltip: 'Clear selected file',
                    onPressed: () => setState(() {
                      if (first) {
                        _firstFile = null;
                        _firstSelection = const [];
                      } else {
                        _secondFile = null;
                        _secondSelection = const [];
                      }
                    }),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              initialValue: categoryKey,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All Categories'),
                ),
                ..._categories.map((category) {
                  final key = _categoryKey(category);
                  if (key == null) return null;
                  return DropdownMenuItem<String?>(
                    value: key,
                    child: Text(_categoryLabel(category)),
                  );
                }).whereType<DropdownMenuItem<String?>>(),
              ],
              onChanged: (value) => setState(() {
                if (first) {
                  _firstCategory = value;
                  _firstSelection = const [];
                } else {
                  _secondCategory = value;
                  _secondSelection = const [];
                }
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _compareSameFile
                        ? 'Select two images to compare'
                        : 'Select Documents',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  'Selected: ${selectedDocuments.length}/${choices.length}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (selectedFile == null)
              const SizedBox(
                height: 72,
                child: Center(child: Text('Select a file to see documents.')),
              )
            else if (choices.isEmpty)
              SizedBox(
                height: 72,
                child: Center(
                  child: Text(
                    'No documents found in this file.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              SizedBox(
                height: 190,
                child: ListView.separated(
                  itemCount: choices.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = choices[index];
                    final id = _entryId(item);
                    if (id == null) {
                      return ListTile(
                        title: _scrollableFileName(_entryLabel(item)),
                        subtitle: const Text('This document has no file ID.'),
                      );
                    }
                    final isSelected = selectedDocuments.any(
                      (document) => _entryId(document) == id,
                    );
                    return CheckboxListTile(
                      key: ValueKey(
                        '${first ? 'first' : 'second'}-document-$id',
                      ),
                      value: isSelected,
                      onChanged: (value) => _toggleDocument(
                        first: first,
                        document: item,
                        selected: value == true,
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      secondary: const Icon(Icons.insert_drive_file_outlined),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: _scrollableFileName(_entryLabel(item)),
                      subtitle: Text(
                        [
                          _text(item, const ['version', 'versionNo']),
                          _text(item, const [
                            'fileType',
                            'extension',
                            'documentType',
                          ]),
                        ].whereType<String>().join(' • '),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ComparisonImage {
  const _ComparisonImage({this.bytes, this.error});

  final Uint8List? bytes;
  final String? error;
}
