import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

String? documentIdFromQrText(String value) {
  final text = value.trim();
  final directId = _positiveId(text);
  if (directId != null) return directId;

  final uri = Uri.tryParse(text);
  if (uri != null) {
    for (final key in const ['documentHeaderId', 'documentId', 'docId', 'id']) {
      final id = _positiveId(uri.queryParameters[key] ?? '');
      if (id != null) return id;
    }

    final segments = uri.pathSegments;
    if (segments.length > 1 &&
        const {
          'document',
          'documents',
          'documentheader',
          'findby',
        }.contains(segments[segments.length - 2].toLowerCase())) {
      return _positiveId(segments.last);
    }
  }

  final labeledId = RegExp(
    r'(?:document(?:[_\s-]?header)?[_\s-]?id|doc[_\s-]?id|id)\s*[:=]\s*(\d+)',
    caseSensitive: false,
  ).firstMatch(text);
  return _positiveId(labeledId?.group(1) ?? '');
}

String? documentIdFromQrResponse(Map<String, dynamic> response) {
  dynamic current = response;
  for (var depth = 0; depth < 4; depth++) {
    if (current is String) return documentIdFromQrText(current);
    if (current is! Map) return null;
    final map = current.cast<Object?, Object?>();
    for (final key in const [
      'documentHeaderId',
      'documentId',
      'headerId',
      'docId',
      'id',
    ]) {
      for (final entry in map.entries) {
        if (entry.key.toString().toLowerCase().replaceAll(
              RegExp(r'[^a-z0-9]'),
              '',
            ) ==
            key.toLowerCase()) {
          final id = _positiveId(entry.value?.toString() ?? '');
          if (id != null) return id;
        }
      }
    }

    Object? nested;
    for (final key in const ['response', 'data', 'result', 'document']) {
      for (final entry in map.entries) {
        if (entry.key.toString().toLowerCase() == key) {
          nested = entry.value;
          break;
        }
      }
      if (nested != null) break;
    }
    current = nested;
  }
  return null;
}

String? resolveQrDocumentId(
  String qrText, {
  Map<String, dynamic>? serverResponse,
}) =>
    (serverResponse == null
        ? null
        : documentIdFromQrResponse(serverResponse)) ??
    documentIdFromQrText(qrText);

String? _positiveId(String value) {
  final id = int.tryParse(value.trim());
  return id != null && id > 0 ? '$id' : null;
}

String? decodeQrCodeImage(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return null;

  final rgba = image
      .convert(numChannels: 4)
      .getBytes(order: img.ChannelOrder.abgr);
  final source = RGBLuminanceSource(
    image.width,
    image.height,
    rgba.buffer.asInt32List(rgba.offsetInBytes, rgba.lengthInBytes ~/ 4),
  );
  final bitmap = BinaryBitmap(GlobalHistogramBinarizer(source));
  try {
    return QRCodeReader().decode(bitmap).text;
  } on NotFoundException {
    return null;
  }
}
