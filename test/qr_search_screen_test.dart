import 'dart:convert';

import 'package:aridocs/core/constants/app_constants.dart';
import 'package:aridocs/models/user_model.dart';
import 'package:aridocs/screens/documents/search/qr_search_screen.dart';
import 'package:aridocs/services/api/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('QR search presents upload and camera before a result', (
    tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        switch (request.url.path) {
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(jsonEncode({'pendingCount': 3}), 200);
          case '/Dms/notifications':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'employeeRole': 'BRANCH ADMIN',
                'roleNamesList': ['BRANCH ADMIN'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'employeeId': 'E026',
                'email': 'person@example.com',
                'name': 'Test User',
              }),
              200,
            );
          default:
            fail('Unexpected QR search request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: QrSearchScreen(user: user, apiService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search by QR code'), findsOneWidget);
    expect(find.text('Scan QR Code'), findsOneWidget);
    expect(find.text('Upload QR Code'), findsOneWidget);
    expect(find.text('Open Camera'), findsOneWidget);
    expect(find.text('Document'), findsNothing);
  });
}
