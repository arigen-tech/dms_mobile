import 'dart:typed_data';

import 'attachment_open_result.dart';

Future<AttachmentOpenResult> openAttachmentFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
}) async {
  throw const AttachmentOpenException(
    'Opening attachments is not supported on this platform.',
  );
}
