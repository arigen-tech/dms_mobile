import 'dart:convert';

import 'package:aridocs/models/user_model.dart';
import 'package:aridocs/screens/documents/approved/approved_documents_screen.dart';
import 'package:aridocs/services/api/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'user approved screen keeps the employee endpoint after active-role lookup',
    (tester) async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.user,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final requestedPaths = <String>[];
      final apiService = ApiService(
        client: MockClient((request) async {
          requestedPaths.add(request.url.path);
          if (request.url.path == '/Dms/api/EmpRole/3/roles/active') {
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'email': 'person@example.com',
                'employeeRole': 'BRANCH ADMIN',
              }),
              200,
            );
          }
          if (request.url.path == '/Dms/api/documents/approved/employee/3') {
            return http.Response(jsonEncode({'response': []}), 200);
          }
          fail('Unexpected API request: ${request.url}');
        }),
      );
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: ApprovedDocumentsScreen(user: user, apiService: apiService),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        requestedPaths,
        containsAll([
          '/Dms/api/EmpRole/3/roles/active',
          '/Dms/api/documents/approved/employee/3',
        ]),
      );
      expect(find.text('No approved documents'), findsOneWidget);
    },
  );
}
