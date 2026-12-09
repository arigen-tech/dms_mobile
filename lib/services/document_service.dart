import '../models/document_model.dart';

class DocumentService {
  const DocumentService();

  List<DocumentModel> get documents => DocumentModel.samples;
}
