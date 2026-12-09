enum DocumentStatus { pending, approved, rejected, trash, shared }

class DocumentModel {
  const DocumentModel({
    required this.id,
    required this.title,
    required this.fileType,
    required this.owner,
    required this.department,
    this.branch = '',
    required this.updatedAt,
    required this.status,
    this.size = '1.2 MB',
    this.headerId,
    this.trashStatusId,
    this.pendingFileNames = const [],
    this.attachments = const [],
    this.documentDetailIds = const [],
    this.duplicateFiles = const [],
    this.originalFilePath,
    this.subject = '',
    this.category = '',
    this.attachmentCount = 0,
  });

  final String id;
  final String title;
  final String fileType;
  final String owner;
  final String department;
  final String branch;
  final DateTime updatedAt;
  final DocumentStatus status;
  final String size;
  final List<String> pendingFileNames;
  final List<Map<String, dynamic>> attachments;
  final List<int> documentDetailIds;
  final List<Map<String, dynamic>> duplicateFiles;
  final String? originalFilePath;
  final String subject;
  final String category;
  final int attachmentCount;

  factory DocumentModel.fromPendingJson(Map<String, dynamic> json) {
    String? text(Iterable<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value is String || value is num) {
          final result = value.toString().trim();
          if (result.isNotEmpty) return result;
        }
      }
      return null;
    }

    String? nestedName(Iterable<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value is Map<String, dynamic>) {
          for (final nameKey in const [
            'name',
            'branchName',
            'departmentName',
            'deptName',
            'categoryName',
            'subjectName',
            'employeeName',
            'userName',
          ]) {
            final name = value[nameKey]?.toString().trim();
            if (name != null && name.isNotEmpty) return name;
          }
        }
      }
      return null;
    }

    String? numericHeaderId(
      Iterable<String> keys, [
      Map<String, dynamic>? map,
    ]) {
      final source = map ?? json;
      for (final key in keys) {
        final value = source[key];
        if (value is num) return value.toInt().toString();
        if (value is String && int.tryParse(value.trim()) != null) {
          return value.trim();
        }
      }
      return null;
    }

    String? nestedHeaderId() {
      for (final key in const [
        'documentHeader',
        'documentHeaderDetails',
        'header',
      ]) {
        final header = json[key];
        if (header is Map<String, dynamic>) {
          final id = numericHeaderId(const [
            'id',
            'documentHeaderId',
            'headerId',
          ], header);
          if (id != null) return id;
        }
      }
      return null;
    }

    int attachedFileCount(List<Map<String, dynamic>> attachments) {
      for (final key in const [
        'noOfAttachedFiles',
        'numberOfAttachedFiles',
        'attachedFileCount',
        'attachmentCount',
        'totalAttachments',
      ]) {
        final value = json[key];
        if (value is num && value.toInt() > 0) return value.toInt();
        if (value != null) {
          final parsed = int.tryParse(value.toString());
          if (parsed != null && parsed > 0) return parsed;
        }
      }
      return attachments.length;
    }

    final title =
        text([
          'originalFileName',
          'title',
          'documentName',
          'fileName',
          'name',
        ]) ??
        'Untitled document';
    final fileName =
        text([
          'originalFileName',
          'fileName',
          'documentName',
          'title',
          'name',
        ]) ??
        '';
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toUpperCase()
        : '';
    final rawDate = text([
      'updatedAt',
      'updatedOn',
      'modifiedOn',
      'createdOn',
      'createdAt',
    ]);
    final dateNumber = rawDate == null ? null : int.tryParse(rawDate);
    final updatedAt = dateNumber != null
        ? DateTime.fromMillisecondsSinceEpoch(dateNumber)
        : DateTime.tryParse(rawDate ?? '') ?? DateTime.now();
    final rawDocumentDetails = json['documentDetails'];
    var documentDetailIds = extractDocumentDetailIds(rawDocumentDetails);
    if (documentDetailIds.isEmpty) {
      for (final key in const [
        'uploadedDocumentList',
        'uploadedFiles',
        'uploadedFileList',
        'attachedFiles',
        'attachments',
      ]) {
        documentDetailIds = extractDocumentDetailIds(json[key]);
        if (documentDetailIds.isNotEmpty) break;
      }
    }
    if (documentDetailIds.isEmpty && _hasAttachmentFields(json)) {
      documentDetailIds = extractDocumentDetailIds([json]);
    }
    final attachments = _extractDocumentAttachments(json);
    final rawDuplicateFiles = json['duplicateFiles'];
    final duplicateFiles = rawDuplicateFiles is List
        ? rawDuplicateFiles.whereType<Map<String, dynamic>>().toList(
            growable: false,
          )
        : const <Map<String, dynamic>>[];
    final pendingFileNames = rawDocumentDetails is List
        ? rawDocumentDetails
              .whereType<Map<String, dynamic>>()
              .where((detail) {
                final status = detail['status']?.toString().toUpperCase();
                return status == null || status == 'PENDING';
              })
              .map(
                (detail) =>
                    (detail['docName'] ??
                            detail['fileName'] ??
                            detail['documentName'])
                        ?.toString()
                        .trim(),
              )
              .whereType<String>()
              .where((name) => name.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    return DocumentModel(
      id:
          text([
            'originalDocumentId',
            'fileNo',
            'fileNumber',
            'id',
            'documentId',
            'documentCode',
            'docId',
          ]) ??
          'Pending document',
      title: title,
      fileType: text(['fileType', 'documentType', 'extension']) ?? extension,
      owner:
          text([
            'owner',
            'employeeName',
            'userName',
            'uploadedByName',
            'uploadedBy',
            'createdBy',
          ]) ??
          nestedName(['employee', 'user', 'owner', 'createdBy']) ??
          'Unknown',
      department:
          text(['departmentName', 'department', 'deptName']) ??
          nestedName(['department', 'dept', 'departmentMaster']) ??
          'Unassigned',
      branch:
          text(['branchName', 'branch']) ??
          nestedName(['branch', 'branchMaster', 'branchDetails']) ??
          '',
      subject:
          text(['subject', 'subjectName', 'documentSubject']) ??
          nestedName(['subjectMaster', 'subject']) ??
          '',
      category:
          text(['categoryName', 'category', 'documentCategory']) ??
          nestedName(['categoryMaster', 'category']) ??
          '',
      attachmentCount: attachedFileCount(attachments),
      updatedAt: updatedAt,
      status: DocumentStatus.pending,
      size: text(['size', 'fileSize']) ?? '—',
      headerId:
          numericHeaderId(const [
            'documentHeaderId',
            'documentHeaderID',
            'headerId',
            'docHeaderId',
          ]) ??
          nestedHeaderId() ??
          numericHeaderId(const ['id', 'originalDocumentId']),
      trashStatusId: documentDetailIds.isNotEmpty
          ? '${documentDetailIds.first}'
          : numericHeaderId(const [
              'documentDetailId',
              'documentDetailID',
              'detailId',
              'detailsId',
              'id',
            ]),
      pendingFileNames: pendingFileNames,
      attachments: attachments,
      documentDetailIds: documentDetailIds,
      duplicateFiles: duplicateFiles,
      originalFilePath: text(['originalFilePath']),
    );
  }

  final String? headerId;
  final String? trashStatusId;

  DocumentModel withStatus(DocumentStatus value) => DocumentModel(
    id: id,
    title: title,
    fileType: fileType,
    owner: owner,
    department: department,
    branch: branch,
    updatedAt: updatedAt,
    status: value,
    size: size,
    headerId: headerId,
    trashStatusId: trashStatusId,
    pendingFileNames: pendingFileNames,
    attachments: attachments,
    documentDetailIds: documentDetailIds,
    duplicateFiles: duplicateFiles,
    originalFilePath: originalFilePath,
    subject: subject,
    category: category,
    attachmentCount: attachmentCount,
  );

  static List<DocumentModel> get samples => [
    DocumentModel(
      id: 'DOC-2401',
      title: 'Quarterly Branch Review',
      fileType: 'PDF',
      owner: 'A. Sharma',
      department: 'Administration',
      updatedAt: DateTime(2026, 10, 28),
      status: DocumentStatus.pending,
    ),
    DocumentModel(
      id: 'DOC-2402',
      title: 'Office Lease Agreement',
      fileType: 'DOCX',
      owner: 'R. Mehta',
      department: 'Legal',
      updatedAt: DateTime(2026, 10, 26),
      status: DocumentStatus.approved,
    ),
    DocumentModel(
      id: 'DOC-2403',
      title: 'Employee Onboarding Pack',
      fileType: 'PDF',
      owner: 'P. Singh',
      department: 'Human Resources',
      updatedAt: DateTime(2026, 10, 24),
      status: DocumentStatus.rejected,
    ),
    DocumentModel(
      id: 'DOC-2404',
      title: 'Asset Inventory 2026',
      fileType: 'XLSX',
      owner: 'N. Das',
      department: 'Finance',
      updatedAt: DateTime(2026, 10, 21),
      status: DocumentStatus.pending,
    ),
    DocumentModel(
      id: 'DOC-2405',
      title: 'Policy and Procedures',
      fileType: 'PDF',
      owner: 'A. Sharma',
      department: 'Operations',
      updatedAt: DateTime(2026, 10, 18),
      status: DocumentStatus.shared,
    ),
    DocumentModel(
      id: 'DOC-2406',
      title: 'Archived Travel Claims',
      fileType: 'PDF',
      owner: 'R. Mehta',
      department: 'Finance',
      updatedAt: DateTime(2026, 10, 12),
      status: DocumentStatus.trash,
    ),
  ];
}

List<Map<String, dynamic>> _extractDocumentAttachments(dynamic value) {
  final maps = <Map<String, dynamic>>[];
  void collect(dynamic current) {
    if (current is Map<String, dynamic>) {
      maps.add(current);
      for (final nested in current.values) {
        collect(nested);
      }
    } else if (current is List) {
      for (final nested in current) {
        collect(nested);
      }
    }
  }

  collect(value);
  const attachmentKeys = [
    'attachedFiles',
    'attachments',
    'attachmentList',
    'attachedFileList',
    'attachedDocumentList',
    'attachedDocList',
    'documentAttachments',
    'documentAttachmentList',
    'documentHeaderAttachments',
    'documentHeaderFiles',
    'uploadedFiles',
    'uploadedFileList',
    'uploadedDocumentList',
    'documentFiles',
    'documentFileList',
    'documentVersionList',
    'fileDetails',
    'attachmentDetails',
    'fileList',
    'files',
    'documentDetails',
  ];

  List<Map<String, dynamic>>? fallback;
  for (final alias in attachmentKeys) {
    for (final map in maps) {
      for (final entry in map.entries) {
        if (_normalizeDocumentKey(entry.key) != _normalizeDocumentKey(alias)) {
          continue;
        }
        final rows = _attachmentRows(entry.value);
        if (rows.isEmpty) continue;
        fallback ??= rows;
        if (rows.any(_hasAttachmentFields)) return rows;
      }
    }
  }

  final standaloneRows = maps
      .where(_hasAttachmentFields)
      .toList(growable: false);
  return standaloneRows.isNotEmpty
      ? standaloneRows
      : fallback ?? const <Map<String, dynamic>>[];
}

List<int> extractDocumentDetailIds(dynamic value) {
  final ids = <int>{};
  const idKeys = {'id', 'documentdetailid', 'detailsid', 'detailid'};
  const detailContainers = ['response', 'data', 'documentDetails', 'details'];

  void collect(dynamic current) {
    if (current is List) {
      for (final item in current) {
        collect(item);
      }
      return;
    }
    if (current is! Map<String, dynamic>) return;

    var foundDetails = false;
    for (final key in detailContainers) {
      if (!current.containsKey(key)) continue;
      foundDetails = true;
      collect(current[key]);
    }
    if (foundDetails) return;

    for (final entry in current.entries) {
      if (!idKeys.contains(_normalizeDocumentKey(entry.key))) continue;
      final id = entry.value is num
          ? (entry.value as num).toInt()
          : int.tryParse(entry.value?.toString() ?? '');
      if (id != null && id > 0) {
        ids.add(id);
      }
    }
  }

  collect(value);
  return ids.toList(growable: false);
}

List<Map<String, dynamic>> _attachmentRows(dynamic value) {
  if (value is Map<String, dynamic>) return [value];
  if (value is! List) return const [];
  return value
      .map((item) {
        if (item is Map<String, dynamic>) return item;
        if (item is String && item.trim().isNotEmpty) {
          return <String, dynamic>{'fileName': item.trim()};
        }
        return null;
      })
      .whereType<Map<String, dynamic>>()
      .toList(growable: false);
}

bool _hasAttachmentFields(Map<String, dynamic> map) {
  const fields = [
    'fileName',
    'docName',
    'originalFileName',
    'originalName',
    'attachedFileName',
    'documentFileName',
    'attachmentName',
    'displayName',
    'filePath',
    'path',
    'fileUrl',
    'documentPath',
    'documentUrl',
    'attachmentId',
    'fileId',
    'documentFileId',
  ];
  final normalizedFields = fields.map(_normalizeDocumentKey).toSet();
  return map.keys.any(
    (key) => normalizedFields.contains(_normalizeDocumentKey(key)),
  );
}

String _normalizeDocumentKey(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
