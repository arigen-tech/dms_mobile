import 'dart:io';

import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'attachment_open_result.dart';

Future<AttachmentOpenResult> openAttachmentFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final fileName = name
      .split(RegExp(r'[/\\]'))
      .last
      .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  if (fileName.isEmpty || fileName == '.' || fileName == '..') {
    throw const AttachmentOpenException('The attachment has an invalid name.');
  }

  try {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      '${DateTime.now().microsecondsSinceEpoch}_$fileName',
    );
    await file.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(file.path, type: mimeType);
    if (result.type != ResultType.done) {
      throw AttachmentOpenException(
        result.message.isEmpty
            ? 'No application could open "$name".'
            : result.message,
      );
    }
    return AttachmentOpenResult.opened;
  } on AttachmentOpenException {
    rethrow;
  } on FileSystemException catch (error) {
    throw AttachmentOpenException('Could not prepare "$name": $error');
  } on PlatformException catch (error) {
    throw AttachmentOpenException('Could not open "$name": ${error.message}');
  } on Exception catch (error) {
    throw AttachmentOpenException('Could not open "$name": $error');
  }
}
