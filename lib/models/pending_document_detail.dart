import 'document_model.dart';

class PendingDocumentDetail {
  const PendingDocumentDetail({
    this.headerId,
    this.branch,
    this.department,
    this.fileNumber,
    this.title,
    this.subject,
    this.category,
    this.uploadedDate,
    this.uploadedBy,
    this.qrCode,
    this.attachments = const [],
    this.documentDetailIds = const [],
  });

  final String? headerId;
  final String? branch;
  final String? department;
  final String? fileNumber;
  final String? title;
  final String? subject;
  final String? category;
  final String? uploadedDate;
  final String? uploadedBy;
  final String? qrCode;
  final List<Map<String, dynamic>> attachments;
  final List<int> documentDetailIds;

  factory PendingDocumentDetail.fromJson(dynamic value) {
    final Map<String, dynamic> root;
    if (value is Map<String, dynamic>) {
      root = value;
    } else if (value is List &&
        value.isNotEmpty &&
        value.every((item) => item is Map<String, dynamic>)) {
      root = {'response': value};
    } else {
      throw const FormatException('Invalid pending document details response.');
    }

    final maps = <Map<String, dynamic>>[];
    void collect(Map<String, dynamic> map) {
      maps.add(map);
      for (final item in map.values) {
        if (item is Map<String, dynamic>) {
          collect(item);
        } else if (item is List) {
          for (final entry in item.whereType<Map<String, dynamic>>()) {
            collect(entry);
          }
        }
      }
    }

    collect(root);

    dynamic findValue(Iterable<String> aliases) {
      final normalizedAliases = aliases.map(_normalizeKey).toSet();
      for (final alias in normalizedAliases) {
        for (final map in maps) {
          for (final entry in map.entries) {
            if (_normalizeKey(entry.key) == alias && entry.value != null) {
              return entry.value;
            }
          }
        }
      }
      return null;
    }

    String? text(Iterable<String> aliases) {
      final result = findValue(aliases);
      if (result is String || result is num) {
        final value = result.toString().trim();
        return value.isEmpty ? null : value;
      }
      if (result is Map<String, dynamic>) {
        for (final key in const [
          'name',
          'departmentName',
          'branchName',
          'categoryName',
          'subjectName',
          'fullName',
          'employeeName',
          'value',
          'email',
        ]) {
          final nested = _mapValue(result, key);
          if (nested is String || nested is num) {
            final value = nested.toString().trim();
            if (value.isNotEmpty) return value;
          }
        }
      }
      return null;
    }

    final rawAttachments = findValue(const [
      'attachedFiles',
      'attachments',
      'attachmentList',
      'attachedFileList',
      'attachedDocumentList',
      'attachedDocList',
      'documentAttachments',
      'documentAttachmentList',
      'documentDetails',
      'documentHeaderAttachments',
      'documentHeaderFiles',
      'documentFiles',
      'documentFileList',
      'documentVersionList',
      'uploadedFiles',
      'uploadedFileList',
      'uploadedDocumentList',
      'fileDetails',
      'attachmentDetails',
      'fileList',
      'files',
    ]);
    final documentDetailIds = extractDocumentDetailIds(
      findValue(const ['documentDetails']),
    );
    final listedAttachments = rawAttachments is List
        ? _attachmentRows(rawAttachments)
        : const <Map<String, dynamic>>[];
    final attachments = listedAttachments.isNotEmpty
        ? listedAttachments
        : _findAttachmentRows(maps);

    final qrCode =
        text(const [
          'qrCode',
          'qrCodeImage',
          'qrImage',
          'qrData',
          'qrCodeData',
          'qrCodeBase64',
          'qrCodeUrl',
          'qr',
        ]) ??
        _findQrValue(maps);

    return PendingDocumentDetail(
      headerId: text(const [
        'documentHeaderId',
        'documentHeaderID',
        'headerId',
        'id',
      ]),
      branch: text(const [
        'branchName',
        'branch',
        'branchDetails',
        'branchMaster',
      ]),
      department: text(const [
        'departmentName',
        'department',
        'departmentDetails',
        'departmentMaster',
        'dept',
        'deptName',
      ]),
      fileNumber: text(const ['fileNo', 'fileNumber', 'documentCode']),
      title: text(const ['title', 'documentTitle', 'documentName']),
      subject: text(const ['subject', 'subjectName', 'documentSubject']),
      category: text(const [
        'categoryName',
        'category',
        'documentCategory',
        'categoryMaster',
      ]),
      uploadedDate: text(const [
        'uploadedDate',
        'uploadedOn',
        'uploadDate',
        'createdOn',
        'createdAt',
        'createdDate',
      ]),
      uploadedBy: text(const [
        'uploadedByName',
        'uploadedBy',
        'uploadBy',
        'userName',
        'employeeName',
        'createdByName',
        'createdBy',
        'uploadedUser',
        'employee',
        'user',
      ]),
      qrCode: qrCode,
      attachments: attachments,
      documentDetailIds: documentDetailIds,
    );
  }
}

String _normalizeKey(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

dynamic _mapValue(Map<String, dynamic> map, String key) {
  final normalized = _normalizeKey(key);
  for (final entry in map.entries) {
    if (_normalizeKey(entry.key) == normalized) return entry.value;
  }
  return null;
}

List<Map<String, dynamic>> _findAttachmentRows(
  List<Map<String, dynamic>> maps,
) {
  for (final map in maps) {
    for (final entry in map.entries) {
      final key = _normalizeKey(entry.key);
      if (entry.value is List &&
          (key.contains('attach') ||
              key.contains('documentfile') ||
              key.contains('documentversion') ||
              key.contains('documentheaderfile') ||
              key.contains('filelist') ||
              key.contains('uploadedfile') ||
              key.contains('filedetails') ||
              key.contains('attachmentdetails') ||
              (key.contains('document') &&
                  !key.contains('category') &&
                  !key.contains('department') &&
                  !key.contains('branch')))) {
        final rows = _attachmentRows(entry.value as List);
        if (rows.isNotEmpty) return rows;
      }
    }
  }
  return maps.where(_hasAttachmentFields).toList(growable: false);
}

List<Map<String, dynamic>> _attachmentRows(List values) => values
    .map((item) {
      if (item is Map<String, dynamic>) return item;
      if (item is String && item.trim().isNotEmpty) {
        return <String, dynamic>{'fileName': item.trim()};
      }
      return null;
    })
    .whereType<Map<String, dynamic>>()
    .toList(growable: false);

bool _hasAttachmentFields(Map<String, dynamic> map) {
  const fileFields = [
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
  if (fileFields.any((key) => _mapValue(map, key) != null)) return true;

  bool hasAny(Iterable<String> keys) =>
      keys.any((key) => _mapValue(map, key) != null);

  return hasAny(const ['name', 'displayName', 'originalName']) &&
      hasAny(const ['year', 'fileYear', 'documentYear']) &&
      hasAny(const ['version', 'versionNo', 'versionNumber']) &&
      hasAny(const ['status', 'documentStatus', 'fileStatus']);
}

String? _findQrValue(List<Map<String, dynamic>> maps) {
  for (final map in maps) {
    for (final entry in map.entries) {
      final key = _normalizeKey(entry.key);
      if (!key.contains('qr')) continue;
      final value = entry.value;
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        for (final nested in value.entries) {
          final nestedKey = _normalizeKey(nested.key);
          if ((nestedKey.contains('image') ||
                  nestedKey.contains('data') ||
                  nestedKey.contains('base64') ||
                  nestedKey == 'url' ||
                  nestedKey == 'src') &&
              nested.value is String &&
              (nested.value as String).trim().isNotEmpty) {
            return (nested.value as String).trim();
          }
        }
      }
    }
  }
  return null;
}
