import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'attachment_open_result.dart';

Future<AttachmentOpenResult> openAttachmentFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  try {
    final link = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = name
      ..style.display = 'none';
    web.document.body?.append(link);
    link.click();
    link.remove();
    Timer(const Duration(minutes: 2), () => web.URL.revokeObjectURL(url));
    return AttachmentOpenResult.downloaded;
  } on Exception catch (error) {
    web.URL.revokeObjectURL(url);
    throw AttachmentOpenException('Could not open "$name": $error');
  }
}
