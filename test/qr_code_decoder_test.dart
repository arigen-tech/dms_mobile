import 'dart:typed_data';

import 'package:aridocs/screens/documents/search/qr_code_decoder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

void main() {
  test('resolves document IDs from server results before QR text', () {
    expect(
      resolveQrDocumentId(
        '154',
        serverResponse: {
          'response': {'documentId': '177'},
        },
      ),
      '177',
    );
    expect(documentIdFromQrText('https://example.com/documents/154'), '154');
    expect(documentIdFromQrText('Annual_Report_2026_v1.pdf'), isNull);
  });

  test('decodes QR image bytes to the document ID', () {
    final matrix = Encoder.encode('154', ErrorCorrectionLevel.h).matrix!;
    const scale = 5;
    final image = img.Image(
      width: matrix.width * scale,
      height: matrix.height * scale,
      numChannels: 4,
    );
    img.fill(image, color: img.ColorRgba8(255, 255, 255, 0xFF));
    for (var x = 0; x < matrix.width; x++) {
      for (var y = 0; y < matrix.height; y++) {
        if (matrix.get(x, y) == 1) {
          img.fillRect(
            image,
            x1: x * scale,
            y1: y * scale,
            x2: x * scale + scale - 1,
            y2: y * scale + scale - 1,
            color: img.ColorRgba8(0, 0, 0, 0xFF),
          );
        }
      }
    }

    final encoded = Uint8List.fromList(img.encodePng(image));
    expect(decodeQrCodeImage(encoded), '154');
    expect(decodeQrCodeImage(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
