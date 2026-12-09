import 'package:flutter_test/flutter_test.dart';

import 'package:aridocs/services/attachment_opener.dart';

void main() {
  test('attachment types resolve to the right viewer MIME type', () {
    expect(attachmentMimeType('report.PDF'), 'application/pdf');
    expect(
      attachmentMimeType('document.docx'),
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
    expect(
      attachmentMimeType('data.xlsx'),
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    expect(attachmentMimeType('unknown.custom'), 'application/octet-stream');
  });

  test('only supported image formats use the in-app image preview', () {
    expect(isImageAttachment('picture.png'), isTrue);
    expect(isImageAttachment('picture.jpeg'), isTrue);
    expect(isImageAttachment('document.pdf'), isFalse);
    expect(isImageAttachment('sheet.xlsx'), isFalse);
  });
}
