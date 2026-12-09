import 'dart:convert';

import 'package:aridocs/core/constants/app_constants.dart';
import 'package:aridocs/services/ocr_search_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('selected OCR search sends query and department document IDs', () async {
    final service = OcrSearchService(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), AppConstants.ocrSelectedSearchUrl);
        expect(request.headers['content-type'], 'application/json');
        expect(jsonDecode(request.body), {
          'query': 'bidar',
          'mysql_original_id': [43, 44],
        });
        return http.Response(
          jsonEncode({
            'results': [
              {'mysql_original_id': 21, 'text': 'Bidar annual report'},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final response = await service.searchSelected(
      query: '  bidar  ',
      mysqlOriginalIds: [43, 44, 43, 0],
    );

    expect(response['results'], hasLength(1));
    expect(response['results'].single['mysql_original_id'], 21);
  });

  test('selected OCR search rejects an empty document ID set', () async {
    final service = OcrSearchService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(service.close);

    await expectLater(
      service.searchSelected(query: 'bidar', mysqlOriginalIds: []),
      throwsA(isA<Exception>()),
    );
  });
}
