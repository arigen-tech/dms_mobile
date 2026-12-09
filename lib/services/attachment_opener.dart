import 'dart:typed_data';

import 'attachment_open_result.dart';
import 'attachment_opener_stub.dart'
    if (dart.library.io) 'attachment_opener_io.dart'
    if (dart.library.html) 'attachment_opener_web.dart'
    as platform;

export 'attachment_open_result.dart';

bool isImageAttachment(String name) {
  final extension = _extension(name);
  return const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(extension);
}

String attachmentMimeType(String name) => switch (_extension(name)) {
  'pdf' => 'application/pdf',
  'doc' => 'application/msword',
  'docx' =>
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls' => 'application/vnd.ms-excel',
  'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt' => 'application/vnd.ms-powerpoint',
  'pptx' =>
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'rtf' => 'application/rtf',
  'odt' => 'application/vnd.oasis.opendocument.text',
  'ods' => 'application/vnd.oasis.opendocument.spreadsheet',
  'odp' => 'application/vnd.oasis.opendocument.presentation',
  'txt' => 'text/plain',
  'csv' => 'text/csv',
  'json' => 'application/json',
  'xml' => 'application/xml',
  'html' || 'htm' => 'text/html',
  'png' => 'image/png',
  'jpg' || 'jpeg' => 'image/jpeg',
  'gif' => 'image/gif',
  'webp' => 'image/webp',
  'bmp' => 'image/bmp',
  'svg' => 'image/svg+xml',
  'zip' => 'application/zip',
  _ => 'application/octet-stream',
};

Future<AttachmentOpenResult> openAttachmentFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
}) => platform.openAttachmentFile(name: name, bytes: bytes, mimeType: mimeType);

String _extension(String name) {
  final fileName = name.split(RegExp(r'[?#]')).first;
  final dot = fileName.lastIndexOf('.');
  return dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
}
