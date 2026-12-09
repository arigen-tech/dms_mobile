enum AttachmentOpenResult { opened, downloaded }

class AttachmentOpenException implements Exception {
  const AttachmentOpenException(this.message);

  final String message;

  @override
  String toString() => message;
}
