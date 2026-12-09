import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants/app_constants.dart';
import 'api/api_service.dart';

class OcrSearchService {
  OcrSearchService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<dynamic> searchSelected({
    required String query,
    required List<int> mysqlOriginalIds,
  }) async {
    final normalizedQuery = query.trim();
    final ids = mysqlOriginalIds.where((id) => id > 0).toSet().toList();
    if (normalizedQuery.isEmpty) {
      throw const ApiException('Enter text to search in the selected files.');
    }
    if (ids.isEmpty) {
      throw const ApiException(
        'No OCR-indexed document files are available for this department.',
      );
    }

    late final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(AppConstants.ocrSelectedSearchUrl),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'query': normalizedQuery,
              'mysql_original_id': ids,
            }),
          )
          .timeout(const Duration(seconds: 60));
    } on Exception catch (error) {
      throw ApiException('Could not search selected OCR files: $error');
    }

    dynamic decoded;
    final body = response.body.trim();
    if (body.isNotEmpty) {
      try {
        decoded = jsonDecode(body);
      } on FormatException {
        throw ApiException(
          'OCR search returned an invalid response (HTTP ${response.statusCode}).',
        );
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(decoded) ??
            'OCR search failed (HTTP ${response.statusCode}).',
      );
    }
    if (decoded == null) {
      throw const ApiException('OCR search returned an empty response.');
    }
    return decoded;
  }

  String? _errorMessage(dynamic response) {
    if (response is! Map) return null;
    for (final key in const ['message', 'detail', 'error']) {
      final value = response[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }
}
