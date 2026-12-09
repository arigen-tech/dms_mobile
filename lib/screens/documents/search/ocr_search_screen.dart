import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../models/dashboard_model.dart';
import '../../../models/pending_document_detail.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';
import '../../../services/attachment_opener.dart';
import '../../../services/ocr_search_service.dart';
import '../../../widgets/common/dms_app_bar.dart';
import '../../../widgets/common/page_header.dart';

class OcrSearchScreen extends StatefulWidget {
  const OcrSearchScreen({
    required this.user,
    this.apiService,
    this.ocrSearchService,
    super.key,
  });

  final UserModel user;
  final ApiService? apiService;
  final OcrSearchService? ocrSearchService;

  @override
  State<OcrSearchScreen> createState() => _OcrSearchScreenState();
}

class _OcrSearchScreenState extends State<OcrSearchScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  late final OcrSearchService _ocrSearchService;
  late final bool _ownsOcrSearchService;
  final TextEditingController _queryController = TextEditingController();
  final GlobalKey _ocrResultsKey = GlobalKey();

  UserModel? _activeUser;
  EmployeeProfile? _profile;
  DashboardCounts? _dashboardCounts;
  List<Map<String, dynamic>> _years = const [];
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _allDocuments = const [];
  List<Map<String, dynamic>> _departmentDocuments = const [];
  List<Map<String, dynamic>> _results = const [];
  String _selectedBranch = '';
  String _selectedDepartment = '';
  String _selectedYear = '';
  String _selectedCategory = '';
  String _selectedStatus = '';
  String? _loadError;
  String? _searchError;
  String _searchedQuery = '';
  String? _loadingDetailsId;
  int _pageSize = 10;
  int _pageIndex = 0;
  bool _isLoading = true;
  bool _isSearching = false;
  bool _hasSearched = false;

  @override
  void initState() {
    super.initState();
    _apiService = widget.apiService ?? ApiService();
    _ownsApiService = widget.apiService == null;
    _ocrSearchService = widget.ocrSearchService ?? OcrSearchService();
    _ownsOcrSearchService = widget.ocrSearchService == null;
    _loadContext();
  }

  @override
  void dispose() {
    _queryController.dispose();
    if (_ownsApiService) _apiService.close();
    if (_ownsOcrSearchService) _ocrSearchService.close();
    super.dispose();
  }

  Future<void> _loadContext() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _searchError = null;
      _hasSearched = false;
      _results = const [];
    });

    try {
      final activeUser = await _apiService.getActiveRole(user: widget.user);
      final contextData = await Future.wait<Object>([
        _apiService.getEmployeeProfile(user: activeUser),
        _apiService.getActiveYears(user: activeUser),
        _apiService.getActiveCategories(user: activeUser),
        _apiService.getDashboardCounts(user: activeUser),
        _apiService.getAllDocumentsForCompare(user: activeUser),
      ]);
      final profile = contextData[0] as EmployeeProfile;
      final allDocuments = contextData[4] as List<Map<String, dynamic>>;
      final scopedDepartments = await _departmentsForRole(activeUser, profile);
      final departmentDocumentGroups = await Future.wait(
        scopedDepartments.map((department) async {
          final departmentId = _departmentId(department);
          if (departmentId == null) return const <Map<String, dynamic>>[];
          final documents = await _apiService.getDocumentsByDepartmentId(
            user: activeUser,
            departmentId: departmentId,
          );
          final fallbackBranchName = activeUser.role == UserRole.branchAdmin
              ? profile.branchName ?? activeUser.branchName
              : _branchNameForDepartment(department, allDocuments);
          return documents
              .map(
                (document) => _addDepartmentContext(
                  document,
                  department,
                  fallbackBranchName: fallbackBranchName,
                  fallbackDepartmentName: departmentId == profile.departmentId
                      ? profile.departmentName
                      : null,
                ),
              )
              .toList(growable: false);
        }),
      );
      final departmentDocuments = departmentDocumentGroups
          .expand((group) => group)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _activeUser = activeUser;
        _profile = profile;
        _years = contextData[1] as List<Map<String, dynamic>>;
        _categories = contextData[2] as List<Map<String, dynamic>>;
        _dashboardCounts = contextData[3] as DashboardCounts;
        _allDocuments = contextData[4] as List<Map<String, dynamic>>;
        _departmentDocuments = departmentDocuments;
        _selectedBranch = activeUser.role == UserRole.systemAdmin
            ? ''
            : profile.branchName ?? activeUser.branchName ?? '';
        _selectedDepartment =
            activeUser.role == UserRole.user ||
                activeUser.role == UserRole.departmentAdmin
            ? profile.departmentName ?? activeUser.departmentName ?? ''
            : '';
        _selectedYear = '';
        _selectedCategory = '';
        _selectedStatus = '';
        _pageIndex = 0;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<List<Map<String, dynamic>>> _departmentsForRole(
    UserModel activeUser,
    EmployeeProfile profile,
  ) async {
    if (activeUser.role == UserRole.systemAdmin) {
      return _apiService.getDepartments(user: activeUser);
    }
    if (activeUser.role == UserRole.branchAdmin) {
      final branchId = profile.branchId;
      if (branchId != null && branchId.trim().isNotEmpty) {
        final departments = await _apiService.getDepartmentsByBranch(
          user: activeUser,
          branchId: branchId,
        );
        return departments
            .map((department) {
              final enriched = Map<String, dynamic>.from(department);
              enriched.putIfAbsent('branchName', () => profile.branchName);
              return enriched;
            })
            .toList(growable: false);
      }
      final branchName = profile.branchName ?? activeUser.branchName;
      if (branchName == null || branchName.trim().isEmpty) {
        throw const ApiException(
          'Your employee profile does not include a branch for OCR search.',
        );
      }
      final departments = await _apiService.getDepartments(user: activeUser);
      return departments
          .where((department) {
            final departmentBranchId = _firstText(department, const [
              'branchId',
              'branchID',
              'branchMasterId',
            ]);
            if (departmentBranchId != null && profile.branchId != null) {
              return departmentBranchId == profile.branchId;
            }
            final value = _departmentBranchName(department);
            return value != null &&
                value.toLowerCase() == branchName.trim().toLowerCase();
          })
          .toList(growable: false);
    }

    final departmentId = profile.departmentId;
    if (departmentId == null || departmentId.trim().isEmpty) {
      throw const ApiException(
        'Your employee profile does not include a department for OCR search.',
      );
    }
    return [
      {
        'id': departmentId,
        'departmentName': profile.departmentName ?? activeUser.departmentName,
        'branchName': profile.branchName ?? activeUser.branchName,
      },
    ];
  }

  String? _departmentId(Map<String, dynamic> department) => _firstText(
    department,
    const ['id', 'departmentId', 'departmentID', 'departmentMasterId'],
  );

  String? _departmentBranchName(Map<String, dynamic> department) =>
      _deepDisplayText(department, const {
        'branch',
        'branchname',
        'branchmaster',
        'branchdetails',
      });

  String? _branchNameForDepartment(
    Map<String, dynamic> department,
    List<Map<String, dynamic>> documents,
  ) {
    final name = _departmentBranchName(department);
    if (name != null) return name;
    final departmentId = _departmentId(department);
    if (departmentId == null) return null;
    for (final document in documents) {
      if (_deepValues(document, const {
        'department',
        'departmentid',
        'departmentmasterid',
        'deptid',
      }).any((value) => value == departmentId)) {
        return _deepDisplayText(document, const {
          'branch',
          'branchname',
          'branchmaster',
          'branchdetails',
        });
      }
    }
    return null;
  }

  Map<String, dynamic> _addDepartmentContext(
    Map<String, dynamic> document,
    Map<String, dynamic> department, {
    String? fallbackBranchName,
    String? fallbackDepartmentName,
  }) {
    final enriched = Map<String, dynamic>.from(document);
    final branchName = _departmentBranchName(department) ?? fallbackBranchName;
    final departmentName =
        _deepDisplayText(department, const {
          'department',
          'departmentname',
          'departmentmaster',
          'dept',
          'deptname',
        }) ??
        _firstText(department, const ['name']) ??
        fallbackDepartmentName;
    if (_deepDisplayText(enriched, const {
          'branch',
          'branchname',
          'branchmaster',
          'branchdetails',
        }) ==
        null) {
      enriched['branchName'] = branchName;
    }
    if (_deepDisplayText(enriched, const {
          'department',
          'departmentname',
          'departmentmaster',
          'dept',
          'deptname',
        }) ==
        null) {
      enriched['departmentName'] = departmentName;
    }
    return enriched;
  }

  Future<void> _search() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      setState(() => _searchError = 'Enter text to search in the documents.');
      return;
    }
    final filteredDepartmentDocuments = _departmentDocuments
        .where(_matchesCurrentFilters)
        .toList(growable: false);
    final ids = <int>{
      ..._mysqlOriginalIds(_filteredDocuments),
      ..._mysqlOriginalIds(
        filteredDepartmentDocuments,
        allowDocumentIdFallback: true,
      ),
    }.toList(growable: false);
    if (ids.isEmpty) {
      setState(() {
        _searchError = _sourceDocuments.isEmpty
            ? 'No documents are available in the selected scope to search.'
            : 'The selected department documents did not return OCR file IDs.';
        _results = const [];
        _hasSearched = true;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchError = null;
      _results = const [];
      _hasSearched = true;
      _searchedQuery = query;
    });
    try {
      final response = await _ocrSearchService.searchSelected(
        query: query,
        mysqlOriginalIds: ids,
      );
      final results = _extractOcrResults(response);
      if (mounted) {
        setState(() => _results = results);
        if (results.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final resultContext = _ocrResultsKey.currentContext;
            if (resultContext != null) {
              Scrollable.ensureVisible(
                resultContext,
                duration: const Duration(milliseconds: 300),
                alignment: 0.08,
              );
            }
          });
        }
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _searchError = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _searchError = error.message);
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _openResult(Map<String, dynamic> result) async {
    final id = _resultDetailsId(result);
    if (id == null) {
      _showMessage('This OCR result does not include a document details ID.');
      return;
    }
    setState(() => _loadingDetailsId = '$id');
    try {
      final resultDetail = await _apiService.findDocumentByDetailsId(
        user: _activeUser ?? widget.user,
        detailsId: '$id',
      );
      final headerId = int.tryParse(resultDetail.headerId?.trim() ?? '');
      if (headerId == null || headerId <= 0) {
        throw const ApiException(
          'The OCR result did not return a valid document header ID.',
        );
      }
      final user = _activeUser ?? widget.user;
      final detail = await _apiService.getAllDocumentDetails(
        user: user,
        documentHeaderId: '$headerId',
      );
      Uint8List? qrCodeBytes;
      String? qrCodeError;
      try {
        qrCodeBytes = await _apiService.getDocumentQrCode(
          user: user,
          documentHeaderId: '$headerId',
        );
      } on ApiException catch (error) {
        qrCodeError = error.message;
      }
      if (!mounted) return;
      setState(() => _loadingDetailsId = null);
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => _OcrResultDetailsSheet(
          detail: detail,
          qrCodeBytes: qrCodeBytes,
          qrCodeError: qrCodeError,
          onAttachmentAction: _openAttachment,
        ),
      );
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _loadingDetailsId = null);
    }
  }

  Future<void> _openAttachment(
    Map<String, dynamic> attachment, {
    required bool download,
  }) async {
    final path = _firstText(attachment, const [
      'filePath',
      'documentPath',
      'fileUrl',
      'documentUrl',
      'path',
      'url',
      'fileName',
      'originalFileName',
    ]);
    if (path == null) {
      _showMessage(
        'This attachment does not include a downloadable file path.',
      );
      return;
    }
    final name =
        _firstText(attachment, const [
          'originalFileName',
          'fileName',
          'documentFileName',
          'attachmentName',
          'name',
        ]) ??
        path.split('/').last;
    try {
      final bytes = await _apiService.getDocumentAttachment(
        user: _activeUser ?? widget.user,
        filePath: path,
        action: download ? 'download' : 'view',
      );
      if (!mounted) return;
      if (download) {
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

  List<Map<String, dynamic>> get _filteredDocuments {
    return _sourceDocuments
        .where(_matchesCurrentFilters)
        .toList(growable: false);
  }

  bool _matchesCurrentFilters(Map<String, dynamic> document) {
    if (!_matchesFilter(document, const {
      'branch',
      'branchname',
      'branchmaster',
      'branchdetails',
    }, _selectedBranch)) {
      return false;
    }
    if (!_matchesFilter(document, const {
      'department',
      'departmentname',
      'departmentmaster',
      'dept',
      'deptname',
    }, _selectedDepartment)) {
      return false;
    }
    if (_selectedYear.isNotEmpty) {
      final values = _deepValues(document, const {
        'year',
        'yearname',
        'financialyear',
        'documentyear',
        'yearmaster',
        'yearmasterid',
      });
      if (!_containsIgnoreCase(values, _selectedYear)) return false;
    }
    if (_selectedCategory.isNotEmpty) {
      final category = _categories.cast<Map<String, dynamic>?>().firstWhere(
        (row) => row != null && _categoryValue(row) == _selectedCategory,
        orElse: () => null,
      );
      final categoryName = category == null ? null : _categoryName(category);
      final values = _deepValues(document, const {
        'category',
        'categoryid',
        'categorymaster',
        'categorymasterid',
        'categoryname',
      });
      if (!_containsIgnoreCase(values, _selectedCategory) &&
          (categoryName == null ||
              !_containsIgnoreCase(values, categoryName))) {
        return false;
      }
    }
    if (_selectedStatus.isNotEmpty &&
        _statusValue(document) != _selectedStatus) {
      return false;
    }
    return true;
  }

  List<Map<String, dynamic>> get _sourceDocuments {
    final isDepartmentScoped =
        _activeUser?.role == UserRole.user ||
        _activeUser?.role == UserRole.departmentAdmin;
    if (isDepartmentScoped && _profile?.departmentId?.isNotEmpty == true) {
      return _departmentDocuments;
    }
    return _allDocuments;
  }

  bool _matchesFilter(
    Map<String, dynamic> document,
    Set<String> aliases,
    String selectedValue,
  ) {
    if (selectedValue.isEmpty) return true;
    final values = _deepValues(document, aliases);
    if (values.isEmpty) return true;
    return _containsIgnoreCase(values, selectedValue);
  }

  String? _statusValue(Map<String, dynamic> document) {
    final status = _deepValues(document, const {
      'status',
      'documentstatus',
      'approvalstatus',
      'documentapprovalstatus',
    });
    final value = status.isEmpty ? '' : status.first.toLowerCase();
    if (value.contains('approved') || value == 'true') return 'Approved';
    if (value.contains('reject')) return 'Rejected';
    if (value.contains('pending') || value == 'false') return 'Pending';
    final approved = _deepValues(document, const {'ifapproved', 'approved'});
    if (approved.any((item) => item.toLowerCase() == 'true')) {
      return 'Approved';
    }
    if (approved.any((item) => item.toLowerCase() == 'false')) {
      return 'Pending';
    }
    return status.isEmpty ? null : status.first;
  }

  List<int> _documentDetailIds(Map<String, dynamic> document) {
    const detailCollections = {
      'attachedfiles',
      'attachments',
      'attachedfilelist',
      'attacheddocumentlist',
      'documentattachments',
      'documentattachmentlist',
      'documentdetails',
      'documentheaderattachments',
      'documentheaderfiles',
      'documentfiles',
      'documentfilelist',
      'documentversionlist',
      'uploadedfiles',
      'uploadedfilelist',
      'uploadeddocumentlist',
      'filedetails',
      'attachmentdetails',
      'filelist',
      'files',
    };
    const idFields = {
      'mysqloriginalid',
      'documentdetailsid',
      'detailsid',
      'detailid',
      'documentdetailid',
      'documentfileid',
      'fileid',
      'id',
    };
    final ids = <int>{};

    void addId(dynamic value) {
      if (value is List) {
        for (final item in value) {
          addId(item);
        }
      } else {
        final id = int.tryParse('$value');
        if (id != null && id > 0) ids.add(id);
      }
    }

    void readDetails(dynamic value) {
      if (value is Map) {
        for (final entry in value.entries) {
          final key = _normalizeKey(entry.key.toString());
          if (idFields.contains(key)) {
            addId(entry.value);
          } else if (detailCollections.contains(key)) {
            readDetails(entry.value);
          }
        }
      } else if (value is List) {
        for (final item in value) {
          readDetails(item);
        }
      }
    }

    void findCollections(dynamic value) {
      if (value is Map) {
        for (final entry in value.entries) {
          if (detailCollections.contains(_normalizeKey(entry.key.toString()))) {
            readDetails(entry.value);
          } else {
            findCollections(entry.value);
          }
        }
      } else if (value is List) {
        for (final item in value) {
          findCollections(item);
        }
      }
    }

    findCollections(document);
    return ids.toList(growable: false);
  }

  List<int> _mysqlOriginalIds(
    List<Map<String, dynamic>> documents, {
    bool allowDocumentIdFallback = false,
  }) {
    final ids = <int>{};
    bool addValue(dynamic value) {
      var found = false;
      if (value is List) {
        for (final item in value) {
          found = addValue(item) || found;
        }
      } else if (value is num) {
        if (value > 0) {
          ids.add(value.toInt());
          found = true;
        }
      } else if (value is String) {
        final parsed = int.tryParse(value.trim());
        if (parsed != null && parsed > 0) {
          ids.add(parsed);
          found = true;
        }
      }
      return found;
    }

    bool visit(dynamic value) {
      var found = false;
      if (value is Map) {
        for (final entry in value.entries) {
          if (_normalizeKey(entry.key.toString()) == 'mysqloriginalid') {
            found = addValue(entry.value) || found;
          } else {
            found = visit(entry.value) || found;
          }
        }
      } else if (value is List) {
        for (final item in value) {
          found = visit(item) || found;
        }
      }
      return found;
    }

    for (final document in documents) {
      final foundMysqlOriginalId = visit(document);
      if (allowDocumentIdFallback && !foundMysqlOriginalId) {
        final detailIds = _documentDetailIds(document);
        if (detailIds.isNotEmpty) {
          ids.addAll(detailIds);
        } else {
          final documentId = int.tryParse('${document['id']}');
          if (documentId != null && documentId > 0) ids.add(documentId);
        }
      }
    }
    return ids.toList(growable: false);
  }

  List<Map<String, dynamic>> _extractOcrResults(dynamic value) {
    if (value == null) return const [];
    if (value is String) {
      final dynamic decoded;
      try {
        decoded = jsonDecode(value);
      } on FormatException {
        throw const FormatException(
          'OCR search returned text instead of structured results.',
        );
      }
      return _extractOcrResults(decoded);
    }
    if (value is List) {
      return value
          .map((item) {
            if (item is Map) return Map<String, dynamic>.from(item);
            if (item is num) {
              return <String, dynamic>{'mysql_original_id': item};
            }
            if (item is String) return <String, dynamic>{'text': item};
            return null;
          })
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
    }
    if (value is Map) {
      const wrappers = [
        'results',
        'matches',
        'documents',
        'files',
        'items',
        'data',
        'response',
        'result',
        'hits',
        'records',
        'searchResults',
        'searchResult',
        'searchResponse',
        'searchData',
        'matchedDocuments',
        'matchedResults',
        'matchingResults',
        'matchingFiles',
        'matchResults',
        'documentResults',
        'ocrResults',
        'ocrResult',
        'resultData',
        'payload',
        'output',
      ];
      for (final key in wrappers) {
        final normalizedKey = _normalizeKey(key);
        for (final entry in value.entries) {
          if (_normalizeKey(entry.key.toString()) == normalizedKey) {
            return _extractOcrResults(entry.value);
          }
        }
      }
      final row = Map<String, dynamic>.from(value);
      if (_resultDetailsId(row) != null ||
          _firstText(row, const [
                'text',
                'snippet',
                'content',
                'extractedText',
              ]) !=
              null) {
        return [row];
      }
      final keyedRows = <Map<String, dynamic>>[];
      for (final entry in value.entries) {
        final id = int.tryParse(entry.key.toString());
        if (id == null || id <= 0) continue;
        if (entry.value is Map) {
          final keyedRow = Map<String, dynamic>.from(entry.value as Map);
          if (_resultDetailsId(keyedRow) == null) {
            keyedRow['mysql_original_id'] = id;
          }
          keyedRows.add(keyedRow);
        } else if (entry.value is String &&
            (entry.value as String).trim().isNotEmpty) {
          keyedRows.add({
            'mysql_original_id': id,
            'text': (entry.value as String).trim(),
          });
        }
      }
      if (keyedRows.isNotEmpty) return keyedRows;
      final message = _firstText(row, const ['message', 'detail']);
      if (message != null &&
          RegExp(
            r'\b(no|zero)\b.*\b(result|match|document)',
            caseSensitive: false,
          ).hasMatch(message)) {
        return const [];
      }
      if (row.isEmpty) return const [];
    }
    final shape = value is Map
        ? 'object with fields: ${value.keys.take(8).join(', ')}'
        : value.runtimeType.toString();
    throw FormatException('OCR search returned an unsupported $shape.');
  }

  int? _resultDetailsId(Map<String, dynamic> result) {
    int? findId(dynamic value, String alias) {
      if (value is Map) {
        for (final entry in value.entries) {
          if (_normalizeKey(entry.key.toString()) == alias) {
            final id = int.tryParse('${entry.value}');
            if (id != null && id > 0) return id;
          }
        }
        for (final nested in value.values) {
          final id = findId(nested, alias);
          if (id != null) return id;
        }
      } else if (value is List) {
        for (final nested in value) {
          final id = findId(nested, alias);
          if (id != null) return id;
        }
      }
      return null;
    }

    for (final alias in const [
      'mysqloriginalid',
      'detailsid',
      'documentdetailsid',
      'detailid',
      'documentdetailid',
      'id',
    ]) {
      final id = findId(result, alias);
      if (id != null) return id;
    }
    return null;
  }

  List<Map<String, dynamic>> get _yearOptions {
    final seen = <String>{};
    return _years
        .where((row) {
          final value = _yearValue(row);
          return value != null && seen.add(value);
        })
        .toList(growable: false);
  }

  List<Map<String, dynamic>> get _categoryOptions {
    final seen = <String>{};
    return _categories
        .where((row) {
          final value = _categoryValue(row);
          return value != null && seen.add(value);
        })
        .toList(growable: false);
  }

  List<String> get _branchOptions => _filterOptions(_sourceDocuments, const {
    'branch',
    'branchname',
    'branchmaster',
    'branchdetails',
  }, _selectedBranch);

  List<String> get _departmentOptions => _filterOptions(
    _sourceDocuments.where((document) {
      return _matchesFilter(document, const {
        'branch',
        'branchname',
        'branchmaster',
        'branchdetails',
      }, _selectedBranch);
    }),
    const {
      'department',
      'departmentname',
      'departmentmaster',
      'dept',
      'deptname',
    },
    _selectedDepartment,
  );

  List<String> _filterOptions(
    Iterable<Map<String, dynamic>> documents,
    Set<String> aliases,
    String selectedValue,
  ) {
    final values = <String>{};
    for (final document in documents) {
      final value = _deepDisplayText(document, aliases);
      if (value != null) values.add(value);
    }
    if (selectedValue.isNotEmpty) values.add(selectedValue);
    final sorted = values.toList()..sort();
    return sorted;
  }

  bool get _canSelectBranch => _activeUser?.role == UserRole.systemAdmin;

  bool get _canSelectDepartment =>
      _activeUser?.role == UserRole.systemAdmin ||
      _activeUser?.role == UserRole.branchAdmin;

  String? _yearValue(Map<String, dynamic> row) =>
      _deepDisplayText(row, const {
        'year',
        'yearname',
        'financialyear',
        'documentyear',
        'yearmaster',
      }) ??
      _firstText(row, const ['id']);

  String? _categoryValue(Map<String, dynamic> row) =>
      _firstText(row, const ['id', 'categoryId', 'categoryMasterId']) ??
      _categoryName(row);

  String? _categoryName(Map<String, dynamic> row) =>
      _firstText(row, const ['categoryName', 'name', 'category']);

  String? _deepDisplayText(dynamic value, Set<String> aliases) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = _normalizeKey(entry.key.toString());
        if (!aliases.contains(key)) continue;
        final nested = entry.value;
        if (nested is String || nested is num) {
          final text = nested.toString().trim();
          if (text.isNotEmpty) return text;
        }
        if (nested is Map) {
          for (final nestedEntry in nested.entries) {
            if (const {
              'name',
              'branchname',
              'departmentname',
              'deptname',
              'categoryname',
              'yearname',
              'value',
            }.contains(_normalizeKey(nestedEntry.key.toString()))) {
              final text = nestedEntry.value?.toString().trim();
              if (text != null && text.isNotEmpty) return text;
            }
          }
        }
      }
      for (final nested in value.values) {
        final text = _deepDisplayText(nested, aliases);
        if (text != null) return text;
      }
    } else if (value is List) {
      for (final nested in value) {
        final text = _deepDisplayText(nested, aliases);
        if (text != null) return text;
      }
    }
    return null;
  }

  Set<String> _deepValues(dynamic value, Set<String> aliases) {
    final values = <String>{};
    void addScalar(dynamic item) {
      if (item is String || item is num || item is bool) {
        final text = item.toString().trim();
        if (text.isNotEmpty) values.add(text);
      }
    }

    void visit(dynamic item) {
      if (item is Map) {
        for (final entry in item.entries) {
          final key = _normalizeKey(entry.key.toString());
          if (aliases.contains(key)) {
            if (entry.value is Map) {
              for (final nestedEntry in (entry.value as Map).entries) {
                if (const {
                  'id',
                  'year',
                  'name',
                  'categoryid',
                  'categoryname',
                  'yearname',
                }.contains(_normalizeKey(nestedEntry.key.toString()))) {
                  addScalar(nestedEntry.value);
                }
              }
            } else {
              addScalar(entry.value);
            }
          }
          visit(entry.value);
        }
      } else if (item is List) {
        for (final child in item) {
          visit(child);
        }
      }
    }

    visit(value);
    return values;
  }

  bool _containsIgnoreCase(Iterable<String> values, String expected) {
    final normalized = expected.trim().toLowerCase();
    return values.any((value) => value.trim().toLowerCase() == normalized);
  }

  String? _firstText(Map<dynamic, dynamic> map, Iterable<String> aliases) {
    final normalizedAliases = aliases.map(_normalizeKey).toSet();
    for (final entry in map.entries) {
      if (!normalizedAliases.contains(_normalizeKey(entry.key.toString()))) {
        continue;
      }
      final value = entry.value;
      if (value is String || value is num) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
    }
    return null;
  }

  String _normalizeKey(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Widget _filterDropdown({
    required String label,
    required String value,
    required String allLabel,
    required List<String> options,
    Map<String, String> optionLabels = const {},
    required bool enabled,
    required ValueChanged<String?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, constraints) => DropdownMenu<String>(
          key: ValueKey('$label-$value'),
          width: constraints.maxWidth,
          initialSelection: value,
          enabled: enabled,
          enableFilter: true,
          enableSearch: true,
          requestFocusOnTap: true,
          label: Text(label),
          inputDecorationTheme: const InputDecorationTheme(
            isDense: true,
            border: OutlineInputBorder(),
          ),
          dropdownMenuEntries: [
            DropdownMenuEntry(value: '', label: allLabel),
            ...options.map(
              (option) => DropdownMenuEntry(
                value: option,
                label: optionLabels[option] ?? option,
              ),
            ),
          ],
          onSelected: onChanged,
        ),
      ),
    );
  }

  String _documentTitle(Map<String, dynamic> document) =>
      _firstText(document, const [
        'title',
        'documentTitle',
        'documentName',
        'originalFileName',
        'fileName',
        'name',
      ]) ??
      'Untitled document';

  String _documentFileNumber(Map<String, dynamic> document) =>
      _firstText(document, const [
        'fileNo',
        'fileNumber',
        'documentCode',
        'originalDocumentId',
      ]) ??
      '—';

  String _documentSubject(Map<String, dynamic> document) =>
      _deepDisplayText(document, const {
        'subject',
        'subjectname',
        'documentsubject',
      }) ??
      '—';

  String _documentUploadDate(Map<String, dynamic> document) =>
      _firstText(document, const [
        'uploadedDate',
        'uploadDate',
        'createdOn',
        'createdAt',
        'uploadedOn',
      ]) ??
      '—';

  int? _countFor(List<String> aliases) {
    for (final alias in aliases) {
      final value = _dashboardCounts?.count(alias);
      if (value != null) return value;
    }
    return null;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filteredDocuments = _filteredDocuments;
    final categoryOptions = _categoryOptions;
    final pageStart = _pageIndex * _pageSize;
    final visibleDocuments = filteredDocuments
        .skip(pageStart)
        .take(_pageSize)
        .toList(growable: false);
    final pageCount = (filteredDocuments.length + _pageSize - 1) ~/ _pageSize;
    final pendingCount = _countFor(const [
      'totalPendingDocumentsByDepartmentId',
      'pendingDocument',
      'pendingCount',
      'pending',
      'totalPendingDocuments',
      'totalPendingDocumentsById',
    ]);
    final searchingSummary =
        'Searching in ${filteredDocuments.length} documents'
        '${pendingCount == null ? '' : ' • $pendingCount pending'}';
    return Scaffold(
      appBar: DmsAppBar(
        title: 'User (OCR) Search',
        actions: [
          IconButton(
            tooltip: 'Reload OCR data',
            onPressed: _isLoading ? null : _loadContext,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading OCR documents...'),
                ],
              ),
            )
          : _loadError != null
          ? _LoadError(message: _loadError!, onRetry: _loadContext)
          : RefreshIndicator(
              onRefresh: _loadContext,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  PageHeader(
                    title: 'OCR document search',
                    subtitle:
                        'Find documents using extracted text, scope filters and file details.',
                    icon: Icons.document_scanner_outlined,
                    compact: true,
                    trailing: CountBadge(
                      label: 'RESULTS',
                      value: '${filteredDocuments.length}',
                    ),
                  ),
                  if (_sourceDocuments.isEmpty) ...[
                    const SizedBox(height: 14),
                    const _MessageCard(
                      message:
                          'No documents are available in the selected scope for OCR search.',
                      isError: false,
                    ),
                  ],
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Search Documents',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 16),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth >= 1000
                                  ? (constraints.maxWidth - 48) / 5
                                  : constraints.maxWidth >= 600
                                  ? (constraints.maxWidth - 12) / 2
                                  : constraints.maxWidth;
                              return Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  SizedBox(
                                    width: width,
                                    child: _filterDropdown(
                                      label: 'Branch',
                                      value: _selectedBranch,
                                      allLabel: 'All Branches',
                                      options: _branchOptions,
                                      enabled: _canSelectBranch,
                                      onChanged: (value) => setState(() {
                                        _selectedBranch = value ?? '';
                                        _selectedDepartment = '';
                                        _pageIndex = 0;
                                        _clearSearchResults();
                                      }),
                                    ),
                                  ),
                                  SizedBox(
                                    width: width,
                                    child: _filterDropdown(
                                      label: 'Department',
                                      value: _selectedDepartment,
                                      allLabel: 'All Departments',
                                      options: _departmentOptions,
                                      enabled: _canSelectDepartment,
                                      onChanged: (value) => setState(() {
                                        _selectedDepartment = value ?? '';
                                        _pageIndex = 0;
                                        _clearSearchResults();
                                      }),
                                    ),
                                  ),
                                  SizedBox(
                                    width: width,
                                    child: _filterDropdown(
                                      label: 'File Year',
                                      value: _selectedYear,
                                      allLabel: 'All Years',
                                      options: _yearOptions
                                          .map(_yearValue)
                                          .whereType<String>()
                                          .toList(growable: false),
                                      enabled: true,
                                      onChanged: (value) => setState(() {
                                        _selectedYear = value ?? '';
                                        _pageIndex = 0;
                                        _clearSearchResults();
                                      }),
                                    ),
                                  ),
                                  SizedBox(
                                    width: width,
                                    child: _filterDropdown(
                                      label: 'Category',
                                      value: _selectedCategory,
                                      allLabel: 'All Categories',
                                      options: _categoryOptions
                                          .map(_categoryValue)
                                          .whereType<String>()
                                          .toList(growable: false),
                                      optionLabels: {
                                        for (final row in categoryOptions)
                                          if (_categoryValue(row) != null)
                                            _categoryValue(row)!:
                                                _categoryName(row) ??
                                                _categoryValue(row)!,
                                      },
                                      enabled: true,
                                      onChanged: (value) => setState(() {
                                        _selectedCategory = value ?? '';
                                        _pageIndex = 0;
                                        _clearSearchResults();
                                      }),
                                    ),
                                  ),
                                  SizedBox(
                                    width: width,
                                    child: _filterDropdown(
                                      label: 'Status',
                                      value: _selectedStatus,
                                      allLabel: 'All Statuses',
                                      options: const [
                                        'Pending',
                                        'Approved',
                                        'Rejected',
                                      ],
                                      enabled: true,
                                      onChanged: (value) => setState(() {
                                        _selectedStatus = value ?? '';
                                        _pageIndex = 0;
                                        _clearSearchResults();
                                      }),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 22),
                          Text(
                            'OCR Text Search',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('ocr-search-query'),
                                  controller: _queryController,
                                  textInputAction: TextInputAction.search,
                                  enabled: _sourceDocuments.isNotEmpty,
                                  onSubmitted: (_) => _search(),
                                  decoration: InputDecoration(
                                    labelText: 'Search Query *',
                                    hintText: 'Enter text to find in files',
                                    prefixIcon: const Icon(Icons.search),
                                    border: const OutlineInputBorder(),
                                    suffixIcon: IconButton(
                                      tooltip: 'Clear search',
                                      onPressed: () {
                                        _queryController.clear();
                                        setState(_clearSearchResults);
                                      },
                                      icon: const Icon(Icons.clear),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                height: 56,
                                child: FilledButton.icon(
                                  onPressed:
                                      _isSearching || _sourceDocuments.isEmpty
                                      ? null
                                      : _search,
                                  icon: _isSearching
                                      ? const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.manage_search),
                                  label: Text(
                                    _isSearching
                                        ? 'Searching...'
                                        : 'Search in Documents',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(searchingSummary),
                          if (_searchError != null) ...[
                            const SizedBox(height: 12),
                            _MessageCard(message: _searchError!, isError: true),
                          ],
                          if (_isSearching) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_searchError == null &&
                      _hasSearched &&
                      !_isSearching &&
                      _results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: _EmptyResults(query: _searchedQuery),
                    ),
                  if (_results.isNotEmpty)
                    Column(
                      key: _ocrResultsKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        Text(
                          'OCR Matches for "$_searchedQuery"',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        ..._results.map((result) {
                          final id = _resultDetailsId(result);
                          final loading =
                              id != null && _loadingDetailsId == '$id';
                          final title =
                              _firstText(result, const [
                                'title',
                                'fileName',
                                'documentName',
                                'name',
                              ]) ??
                              (id == null
                                  ? 'OCR match'
                                  : 'Document details #$id');
                          final snippet = _firstText(result, const [
                            'snippet',
                            'text',
                            'content',
                            'extractedText',
                            'matchedText',
                          ]);
                          return Card(
                            child: ListTile(
                              minVerticalPadding: 12,
                              leading: const CircleAvatar(
                                child: Icon(Icons.manage_search),
                              ),
                              title: Text(title),
                              subtitle: snippet == null
                                  ? null
                                  : Text(
                                      snippet,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              trailing: loading
                                  ? const SizedBox.square(
                                      dimension: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.chevron_right),
                              onTap: loading ? null : () => _openResult(result),
                            ),
                          );
                        }),
                      ],
                    ),
                  if (!_hasSearched) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Documents (${filteredDocuments.length})',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  ),
                                  const Text('Show:'),
                                  const SizedBox(width: 8),
                                  DropdownButton<int>(
                                    value: _pageSize,
                                    items: const [10, 25, 50]
                                        .map(
                                          (size) => DropdownMenuItem(
                                            value: size,
                                            child: Text('$size'),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (size) {
                                      if (size == null) return;
                                      setState(() {
                                        _pageSize = size;
                                        _pageIndex = 0;
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (filteredDocuments.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  _sourceDocuments.isEmpty
                                      ? 'No documents are available in the selected scope.'
                                      : 'No documents match the selected filters.',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            else
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: DataTable(
                                  columns: const [
                                    DataColumn(label: Text('#')),
                                    DataColumn(label: Text('Title')),
                                    DataColumn(label: Text('File No')),
                                    DataColumn(label: Text('Subject')),
                                    DataColumn(label: Text('Upload Date')),
                                  ],
                                  rows: [
                                    for (
                                      var index = 0;
                                      index < visibleDocuments.length;
                                      index++
                                    )
                                      DataRow(
                                        cells: [
                                          DataCell(
                                            Text('${pageStart + index + 1}'),
                                          ),
                                          DataCell(
                                            Text(
                                              _documentTitle(
                                                visibleDocuments[index],
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              _documentFileNumber(
                                                visibleDocuments[index],
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              _documentSubject(
                                                visibleDocuments[index],
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              _documentUploadDate(
                                                visibleDocuments[index],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            if (pageCount > 1)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    '${pageStart + 1}–${(pageStart + _pageSize).clamp(0, filteredDocuments.length)} of ${filteredDocuments.length}',
                                  ),
                                  IconButton(
                                    tooltip: 'Previous page',
                                    onPressed: _pageIndex == 0
                                        ? null
                                        : () => setState(() => _pageIndex--),
                                    icon: const Icon(Icons.chevron_left),
                                  ),
                                  IconButton(
                                    tooltip: 'Next page',
                                    onPressed: _pageIndex + 1 >= pageCount
                                        ? null
                                        : () => setState(() => _pageIndex++),
                                    icon: const Icon(Icons.chevron_right),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  void _clearSearchResults() {
    _searchError = null;
    _hasSearched = false;
    _results = const [];
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Icon(Icons.search_off, size: 44),
        const SizedBox(height: 8),
        Text(
          query.isEmpty
              ? 'Enter a query to search OCR text.'
              : 'No OCR matches found for "$query".',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: isError ? colors.errorContainer : colors.surfaceContainerHighest,
      child: Padding(padding: const EdgeInsets.all(14), child: Text(message)),
    );
  }
}

class _OcrResultDetailsSheet extends StatefulWidget {
  const _OcrResultDetailsSheet({
    required this.detail,
    required this.qrCodeBytes,
    required this.qrCodeError,
    required this.onAttachmentAction,
  });

  final PendingDocumentDetail detail;
  final Uint8List? qrCodeBytes;
  final String? qrCodeError;
  final Future<void> Function(
    Map<String, dynamic> attachment, {
    required bool download,
  })
  onAttachmentAction;

  @override
  State<_OcrResultDetailsSheet> createState() => _OcrResultDetailsSheetState();
}

class _OcrResultDetailsSheetState extends State<_OcrResultDetailsSheet> {
  final Set<String> _loading = {};

  Future<void> _runAction(
    Map<String, dynamic> attachment, {
    required bool download,
  }) async {
    final key = _attachmentPath(attachment) ?? attachment.toString();
    setState(() => _loading.add(key));
    try {
      await widget.onAttachmentAction(attachment, download: download);
    } finally {
      if (mounted) setState(() => _loading.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final theme = Theme.of(context);
    return FractionallySizedBox(
      heightFactor: 0.86,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    detail.title ?? 'Document details',
                    style: theme.textTheme.titleLarge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _MetadataGrid(detail: detail),
                const SizedBox(height: 16),
                Text('QR Code', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (widget.qrCodeBytes != null)
                  Center(
                    child: Image.memory(
                      widget.qrCodeBytes!,
                      width: 180,
                      height: 180,
                      errorBuilder: (context, error, stackTrace) =>
                          const _MessageCard(
                            message:
                                'The document QR image could not be shown.',
                            isError: true,
                          ),
                    ),
                  )
                else
                  _MessageCard(
                    message: widget.qrCodeError ?? 'QR code is unavailable.',
                    isError: true,
                  ),
                const SizedBox(height: 16),
                Text('Files and versions', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (detail.attachments.isEmpty)
                  const _MessageCard(
                    message:
                        'No attachment files were returned for this document.',
                    isError: false,
                  )
                else
                  ...detail.attachments.map((attachment) {
                    final name = _attachmentName(attachment);
                    final path = _attachmentPath(attachment);
                    final loading = _loading.contains(
                      path ?? attachment.toString(),
                    );
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.insert_drive_file_outlined),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: path == null || loading
                                      ? null
                                      : () => _runAction(
                                          attachment,
                                          download: false,
                                        ),
                                  icon: loading
                                      ? const SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.visibility_outlined),
                                  label: const Text('View'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: path == null || loading
                                      ? null
                                      : () => _runAction(
                                          attachment,
                                          download: true,
                                        ),
                                  icon: const Icon(Icons.download_outlined),
                                  label: const Text('Download'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataGrid extends StatelessWidget {
  const _MetadataGrid({required this.detail});

  final PendingDocumentDetail detail;

  @override
  Widget build(BuildContext context) {
    final values = <(String, String?)>[
      ('File no.', detail.fileNumber),
      ('Department', detail.department),
      ('Branch', detail.branch),
      ('Uploaded', detail.uploadedDate),
      ('Uploaded by', detail.uploadedBy),
      ('Category', detail.category),
      ('Subject', detail.subject),
    ].where((item) => item.$2?.trim().isNotEmpty == true).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 16,
          runSpacing: 16,
          children: values
              .map(
                (item) => SizedBox(
                  width: 220,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.$1,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(item.$2!),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

String? _attachmentPath(Map<String, dynamic> attachment) =>
    _mapText(attachment, const [
      'filePath',
      'documentPath',
      'fileUrl',
      'documentUrl',
      'path',
      'url',
      'fileName',
      'originalFileName',
    ]);

String _attachmentName(Map<String, dynamic> attachment) =>
    _mapText(attachment, const [
      'originalFileName',
      'fileName',
      'documentFileName',
      'attachmentName',
      'name',
    ]) ??
    _attachmentPath(attachment)?.split('/').last ??
    'Document file';

String? _mapText(Map<dynamic, dynamic> map, Iterable<String> aliases) {
  final normalized = aliases.map(_normalizeKeyStatic).toSet();
  for (final entry in map.entries) {
    if (!normalized.contains(_normalizeKeyStatic(entry.key.toString()))) {
      continue;
    }
    if (entry.value is String || entry.value is num) {
      final value = entry.value.toString().trim();
      if (value.isNotEmpty) return value;
    }
  }
  return null;
}

String _normalizeKeyStatic(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
