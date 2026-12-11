import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:aridocs/core/constants/app_constants.dart';
import 'package:aridocs/models/dashboard_model.dart';
import 'package:aridocs/models/document_model.dart';
import 'package:aridocs/models/pending_document_detail.dart';
import 'package:aridocs/models/user_model.dart';
import 'package:aridocs/services/api/api_service.dart';
import 'package:aridocs/services/dashboard_service.dart';

void main() {
  test('employee image loads from the authenticated image endpoint', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/Dms/employee/getImageSrc/3');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response(
          jsonEncode({
            'response':
                'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l0sAAAAASUVORK5CYII=',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(service.close);

    final image = await service.getEmployeeImage(user: user);
    expect(image.sublist(0, 8), [
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ]);
  });

  test(
    'document search loads all years and posts the selected filters',
    () async {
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
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          if (request.method == 'GET') {
            expect(request.url.path, '/Dms/YearMaster/findAll');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 2026, 'yearName': '2026'},
                ],
              }),
              200,
            );
          }

          expect(request.method, 'POST');
          expect(request.url.path, '/Dms/api/documents/search');
          expect(jsonDecode(request.body), {
            'fileNo': 'F-9',
            'title': 'Annual report',
            'subject': 'Budget',
            'version': '2.1',
            'categoryId': 4,
            'branchId': 2,
            'departmentId': 20,
            'metadata': [
              {'key': 'bidar', 'value': '1'},
            ],
            'page': 0,
            'size': 5,
            'yearId': 2026,
          });
          return http.Response(
            jsonEncode({
              'response': [
                {'id': 44, 'fileNo': 'F-9', 'title': 'Annual report'},
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(service.close);

      final years = await service.getAllYears(user: user);
      final results = await service.searchDocuments(
        user: user,
        fileNo: 'F-9',
        title: 'Annual report',
        subject: 'Budget',
        version: '2.1',
        categoryId: 4,
        branchId: 2,
        departmentId: 20,
        metadata: const [
          {'key': 'bidar', 'value': '1'},
        ],
        page: 0,
        size: 5,
        yearId: 2026,
      );

      expect(years.single['yearName'], '2026');
      expect(
        (results as Map<String, dynamic>)['response'],
        isA<List<dynamic>>(),
      );
    },
  );

  test('saveDocument includes optional metadata in the save payload', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/Dms/api/documents/save');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['metadata'], [
          {'id': '', 'key': 'hey', 'value': '1'},
        ]);
        expect(body['archive'], false);
        return http.Response(
          jsonEncode({
            'response': {
              'documentHeader': {'id': 171},
            },
            'status': 200,
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    await service.saveDocument(
      user: user,
      documentHeader: const {'id': null, 'fileNo': '22222'},
      filePaths: const [
        {'path': 'Main_Branch/IT/2026/Images/file.png'},
      ],
      metadata: const [
        {'id': '', 'key': 'hey', 'value': '1'},
      ],
    );
  });

  test('shared documents load from the shared-with-me endpoint', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/Dms/document-share/shared-with-me');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response(
          jsonEncode({
            'response': [
              {'id': 153, 'fileNo': 'S-153', 'title': 'Shared document'},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final documents = await service.getDocumentsSharedWithMe(user: user);

    expect(documents, hasLength(1));
    expect(documents.single.headerId, '153');
    expect(documents.single.title, 'Shared document');
    expect(documents.single.status, DocumentStatus.shared);
  });

  test(
    'approved documents and share lookup use employee and document IDs',
    () async {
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
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          if (request.url.path == '/Dms/api/documents/approvedByEmp') {
            expect(request.method, 'GET');
            expect(request.headers['employeeid'], '3');
            expect(
              request.url.queryParameters.containsKey('employeeId'),
              isFalse,
            );
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 152,
                    'fileNo': 'dfsf',
                    'title': 'Approved file',
                    'subject': 'Quarterly update',
                    'categoryMaster': {'name': 'Finance'},
                    'attachments': [],
                    'documentDetails': [
                      {'id': 201},
                      {'id': 202},
                    ],
                    'uploadedDocumentList': [
                      {
                        'id': 999,
                        'originalName': 'approved-report.pdf',
                        'filePath': 'Main_Branch/Finance/approved-report.pdf',
                      },
                    ],
                    'noOfAttachedFiles': 2,
                  },
                ],
              }),
              200,
            );
          }
          expect(request.url.path, '/Dms/document-share/document/152/shares');
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode({
              'response': [
                {'email': 'recipient@example.com', 'status': 'SHARED'},
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(service.close);

      final documents = await service.getApprovedDocuments(user: user);
      expect(documents.single.headerId, '152');
      expect(documents.single.status, DocumentStatus.approved);
      expect(documents.single.subject, 'Quarterly update');
      expect(documents.single.category, 'Finance');
      expect(documents.single.attachmentCount, 2);
      expect(documents.single.documentDetailIds, [201, 202]);
      expect(
        documents.single.attachments.single['originalName'],
        'approved-report.pdf',
      );
      final shares = await service.getDocumentShares(
        user: user,
        documentHeaderId: documents.single.headerId!,
      );
      expect(shares.single['email'], 'recipient@example.com');
    },
  );

  test('document sharing uses employee, detail, and recipient IDs', () async {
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
        if (request.method == 'GET') {
          expect(request.url.path, '/Dms/employee/current/branch-department');
          return http.Response(
            jsonEncode({
              'response': [
                {'id': 45, 'name': 'Alicia', 'active': true},
              ],
              'status': 200,
            }),
            200,
          );
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/Dms/document-share/share');
        expect(jsonDecode(request.body), {
          'documentHeaderId': 168,
          'documentDetailIds': [212],
          'recipientIds': [45, 46],
          'endTime': null,
        });
        return http.Response(jsonEncode({'status': 200}), 200);
      }),
    );
    addTearDown(service.close);

    final employees = await service.getCurrentBranchDepartmentEmployees(
      user: user,
    );
    expect(employees.single['id'], 45);
    await service.shareDocument(
      user: user,
      documentHeaderId: '168',
      documentDetailIds: [212],
      recipientIds: [45, 46],
      endTime: null,
    );
  });

  test('document sharing surfaces the server result on failure', () async {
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
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'response': {
              'shareId': null,
              'documentName': 'testing',
              'sharedTo': [],
              'status': 'Created 0 total shares',
            },
          }),
          400,
        ),
      ),
    );
    addTearDown(service.close);

    await expectLater(
      service.shareDocument(
        user: user,
        documentHeaderId: '168',
        documentDetailIds: [212],
        recipientIds: [45],
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'Could not share the document: Created 0 total shares',
        ),
      ),
    );
  });

  test(
    'trash status uses the delete-status endpoint and isDeleted query',
    () async {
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
          expect(request.method, 'PUT');
          expect(request.url.path, '/Dms/api/documents/delete-status/206');
          expect(request.url.queryParameters['isDeleted'], 'true');
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          expect(request.headers['authorization'], 'Bearer access-token');
          return http.Response(jsonEncode({'status': 200}), 200);
        }),
      );
      addTearDown(service.close);

      await service.setDocumentTrashStatus(
        user: user,
        documentDetailId: '206',
        isDeleted: true,
      );
    },
  );

  test(
    'trash status resolves detail IDs from the backend when list omits them',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.branchAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final requested = <String>[];
      final service = ApiService(
        client: MockClient((request) async {
          requested.add(request.url.path);
          if (request.url.path ==
              '/Dms/api/documents/byDocumentHeader/100/ALL') {
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'documentHeaderId': 100,
                'documentDetails': [
                  {'id': 213, 'docName': 'report.pdf'},
                ],
              }),
              200,
            );
          }
          expect(request.url.path, '/Dms/api/documents/delete-status/213');
          expect(request.method, 'PUT');
          expect(request.url.queryParameters['isDeleted'], 'true');
          return http.Response(jsonEncode({'status': 200}), 200);
        }),
      );
      addTearDown(service.close);

      await service.setDocumentTrashStatusForDocument(
        user: user,
        documentHeaderId: '100',
        documentDetailIds: const [],
        isDeleted: true,
      );

      expect(requested, [
        '/Dms/api/documents/byDocumentHeader/100/ALL',
        '/Dms/api/documents/delete-status/213',
      ]);
    },
  );

  test(
    'user approved documents and edit details use header ID routes',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.user,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final service = ApiService(
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer access-token');
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          if (request.url.path == '/Dms/api/documents/approved/employee/3') {
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 90,
                    'fileNo': 'A-90',
                    'title': 'Approved file',
                    'documentDetails': [
                      {'id': 201, 'docName': 'approved.pdf'},
                    ],
                  },
                ],
              }),
              200,
            );
          }
          expect(request.url.path, '/Dms/api/documents/findBy/154');
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode({
              'response': {
                'documentHeader': {
                  'id': 154,
                  'fileNo': 'A-154',
                  'title': 'Editable file',
                },
                'documentDetails': [
                  {'year': '2026', 'yearId': 3, 'version': '1.0.0'},
                ],
              },
            }),
            200,
          );
        }),
      );
      addTearDown(service.close);

      final documents = await service.getApprovedDocuments(user: user);
      final header = await service.getDocumentHeaderById(
        user: user,
        documentHeaderId: '154',
      );

      expect(documents.single.headerId, '90');
      expect(documents.single.status, DocumentStatus.approved);
      expect(header['id'], 154);
      expect(header['documentDetails'], isA<List<dynamic>>());
    },
  );

  test('rejected APIs use the active role, employee, and header IDs', () async {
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
          case '/Dms/branchmaster/findActiveRole':
            return http.Response(
              jsonEncode({
                'response': [
                  {'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'branchName': 'Main Branch',
                'departmentName': 'IT',
                'employeeRole': 'BRANCH ADMIN',
                'roleNamesList': ['BRANCH ADMIN'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findAll':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/documents/rejectedByEmp':
            expect(request.headers['employeeid'], '3');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 153, 'fileNo': 'R-153', 'title': 'Rejected file'},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/byDocumentHeader/153/REJECTED':
            return http.Response(
              jsonEncode({
                'id': 153,
                'title': 'Rejected file',
                'branchName': 'Main Branch',
                'departmentName': 'IT',
              }),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    final branches = await service.getActiveRoleBranches(user: user);
    final activeUser = await service.getActiveRole(user: user);
    final departments = await service.getDepartments(user: user);
    final documents = await service.getRejectedDocuments(user: user);
    final details = await service.getRejectedDocumentDetails(
      user: user,
      documentHeaderId: '153',
    );

    expect(branches.single['branchName'], 'Main Branch');
    expect(activeUser.branchName, 'Main Branch');
    expect(departments, isEmpty);
    expect(documents.single.headerId, '153');
    expect(documents.single.status, DocumentStatus.rejected);
    expect(details.title, 'Rejected file');
  });

  test('user rejected documents use employee details and view routes', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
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
          case '/Dms/api/documents/rejected/employee/3':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 127, 'fileNo': 'R-127', 'title': 'Rejected file'},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/byDocumentHeader/127/REJECTED':
            return http.Response(
              jsonEncode({'id': 127, 'title': 'Rejected file'}),
              200,
            );
          case '/Dms/api/documents/download/Main_Branch/IT/2025/Resumes/1.02/AGT_Resumes_2025_1.02_20260611_163654956_1.pdf':
            expect(request.url.queryParameters['action'], 'view');
            return http.Response.bytes([0x25, 0x50, 0x44, 0x46], 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    final documents = await service.getRejectedDocuments(user: user);
    final details = await service.getRejectedDocumentDetails(
      user: user,
      documentHeaderId: '127',
    );
    final attachment = await service.getDocumentAttachment(
      user: user,
      filePath:
          'Main_Branch/IT/2025/Resumes/1.02/AGT_Resumes_2025_1.02_20260611_163654956_1.pdf',
    );

    expect(documents.single.headerId, '127');
    expect(documents.single.status, DocumentStatus.rejected);
    expect(details.title, 'Rejected file');
    expect(attachment, [0x25, 0x50, 0x44, 0x46]);
  });

  test(
    'trash list uses the employee endpoint and preserves file details',
    () async {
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
          expect(request.url.path, '/Dms/api/documents/approvedTrashByEmp');
          expect(request.headers['employeeid'], '3');
          return http.Response(
            jsonEncode({
              'response': [
                {
                  'id': 40,
                  'title': 'Trashed receipt',
                  'documentDetails': [
                    {
                      'docName': 'receipt.png',
                      'path': 'Noida/IT/2024/Receipt/L2.06/receipt.png',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(service.close);

      final documents = await service.getTrashDocuments(user: user);

      expect(documents.single.headerId, '40');
      expect(documents.single.status, DocumentStatus.trash);
      expect(documents.single.attachments.single['docName'], 'receipt.png');
    },
  );

  test('duplicate list uses the authenticated GET endpoint', () async {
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
        expect(request.method, 'GET');
        expect(request.url.path, '/Dms/api/documents/duplicates');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response(
          jsonEncode({
            'response': [
              {
                'originalDocumentId': 42,
                'originalFileName': 'Duplicate report.pdf',
                'originalFilePath': 'reports/duplicate-report.pdf',
                'duplicateFiles': [
                  {
                    'duplicateId': 43,
                    'duplicateFileName': 'Duplicate report copy.pdf',
                    'duplicateFilePath': 'reports/duplicate-report-copy.pdf',
                  },
                ],
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final duplicates = await service.getDuplicateDocuments(user: user);

    expect(duplicates.single.headerId, '42');
    expect(duplicates.single.id, '42');
    expect(duplicates.single.title, 'Duplicate report.pdf');
    expect(duplicates.single.originalFilePath, 'reports/duplicate-report.pdf');
    expect(duplicates.single.duplicateFiles.single['duplicateId'], 43);
  });

  test('pending user role APIs load data and update by role ID', () async {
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
          case '/Dms/employee/pending-by-branch':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 63,
                    'name': 'Pending User',
                    'branch': {'id': 3, 'name': 'Bhubaneswar'},
                    'role': null,
                  },
                ],
              }),
              200,
            );
          case '/Dms/RoleMaster/findActiveRole':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 4, 'roleCode': 102, 'role': 'BRANCH ADMIN'},
                ],
              }),
              200,
            );
          case '/Dms/employee/63/role':
            expect(request.method, 'PUT');
            expect(jsonDecode(request.body), {'roleId': '4'});
            return http.Response(
              jsonEncode({'message': 'Role updated successfully.'}),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    final employees = await service.getPendingEmployeesByBranch(user: user);
    final roles = await service.getActiveEmployeeRoles(user: user);
    await service.updateEmployeeRole(
      user: user,
      employeeId: employees.single['id'].toString(),
      roleId: int.parse(roles.single['id'].toString()),
    );

    expect(employees.single['name'], 'Pending User');
    expect(roles.single['role'], 'BRANCH ADMIN');
  });

  test(
    'pending documents use the selected branch and department IDs',
    () async {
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
          expect(request.method, 'GET');
          expect(request.url.path, '/Dms/api/documents/pendingByBranch/12/34');
          expect(request.headers['authorization'], 'Bearer access-token');
          return http.Response(jsonEncode([]), 200);
        }),
      );
      addTearDown(service.close);

      final documents = await service.getPendingDocuments(
        user: user,
        branchId: '12',
        departmentId: '34',
      );

      expect(documents, isEmpty);
    },
  );

  test('audit logs load from the authenticated audit endpoint', () async {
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
        expect(request.method, 'GET');
        expect(request.url.path, '/Dms/api/documents/getAllDocumentsAuditLog');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response(
          jsonEncode([
            {
              'logId': 1,
              'employeeId': 3,
              'employeeName': 'DEEWAN SINGH',
              'formName': 'LoginPage',
              'activity': 'User Login',
              'branchId': 1,
              'departmentId': 1,
              'ipAddress': '127.0.0.1 (localhost)',
              'status': 'Success',
              'createdAt': '2025-09-12T14:25:43',
            },
          ]),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final logs = await service.getDocumentsAuditLogs(user: user);

    expect(logs.single['formName'], 'LoginPage');
    expect(logs.single['employeeName'], 'DEEWAN SINGH');
  });

  test('upload report search posts filters and parses report rows', () async {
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
        expect(request.method, 'POST');
        expect(request.url.path, '/Dms/jasper-report/search');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(jsonDecode(request.body), {
          'branchId': 2,
          'departmentId': '6',
          'categoryId': '4',
          'empId': null,
          'fromDate': '2026-02-01',
          'toDate': '2026-02-02',
          'actionTypes': ['APPROVE'],
        });
        return http.Response(
          jsonEncode([
            {
              'reportId': 2,
              'documentHdId': 112,
              'documentDtId': 124,
              'departmentId': 6,
              'branchId': 2,
              'categoryId': 4,
              'empId': 46,
              'documentName': 'DOC001',
              'title': 'Title',
              'subject': 'Subject',
              'category': 'Budget Allocation Report',
              'fileName': 'DOC_Budget_Allocation_Report_2023_L2.05.jpg',
              'version': 'L2.05',
              'actionType': 'APPROVE',
              'actionDate': [2026, 2, 2, 12, 24, 43],
              'actionBy': 'admin@example.com',
              'status': 'SUCCESS',
            },
          ]),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final reports = await service.searchUploadReports(
      user: user,
      branchId: '2',
      departmentId: '6',
      categoryId: '4',
      actionTypes: ['APPROVE'],
      fromDate: '2026-02-01',
      toDate: '2026-02-02',
    );

    expect(reports.single['documentName'], 'DOC001');
    expect(reports.single['actionDate'], [2026, 2, 2, 12, 24, 43]);
  });

  test(
    'uploaded audit actions request server files for view, print, and Excel',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.branchAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final requestedFlags = <String>[];
      final service = ApiService(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/Dms/jasper-report/uploaded-files');
          expect(request.headers['authorization'], 'Bearer access-token');
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          expect(request.url.queryParameters['actionType'], 'UPLOAD');
          expect(request.url.queryParameters['employeeId'], '0');
          final flag = request.url.queryParameters['flag']!;
          requestedFlags.add(flag);
          if (flag == 'D' || flag == 'P') {
            expect(request.url.queryParameters['branchId'], '2');
            expect(request.url.queryParameters['departmentId'], '6');
            expect(request.url.queryParameters['categoryId'], '4');
            return http.Response.bytes(
              '%PDF-1.7\n%%EOF'.codeUnits,
              200,
              headers: {
                'content-type': 'application/pdf',
                'content-disposition': 'attachment; filename="audit-$flag.pdf"',
              },
            );
          }
          expect(flag, 'E');
          expect(request.url.queryParameters['branchId'], '0');
          expect(request.url.queryParameters['departmentId'], '0');
          expect(request.url.queryParameters['categoryId'], '0');
          return http.Response.bytes(
            [0x50, 0x4B, 0x03, 0x04],
            200,
            headers: {
              'content-type':
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              'content-disposition': 'attachment; filename="audit.xlsx"',
            },
          );
        }),
      );
      addTearDown(service.close);

      final view = await service.generateUploadedFilesReport(
        user: user,
        flag: 'D',
        branchId: '2',
        departmentId: '6',
        categoryId: '4',
      );
      final print = await service.generateUploadedFilesReport(
        user: user,
        flag: 'P',
        branchId: '2',
        departmentId: '6',
        categoryId: '4',
      );
      final excel = await service.generateUploadedFilesReport(
        user: user,
        flag: 'E',
      );

      expect(view.fileName, 'audit-D.pdf');
      expect(view.mimeType, 'application/pdf');
      expect(print.fileName, 'audit-P.pdf');
      expect(print.mimeType, 'application/pdf');
      expect(excel.fileName, 'audit.xlsx');
      expect(
        excel.mimeType,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      expect(requestedFlags, ['D', 'P', 'E']);
    },
  );

  test('uploaded document export posts PDF and Excel filters', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final requestedTypes = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/Dms/api/documents/export/ById');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final docType = body['docType'] as String;
        requestedTypes.add(docType);
        expect(body, {
          'branchId': 1,
          'departmentId': 1,
          'employeeId': '3',
          'startDate': '2025-11-24T18:30:00.000Z',
          'endDate': '2026-11-25T18:29:59.999Z',
          'docType': docType,
        });
        if (docType == 'PDF') {
          return http.Response.bytes(
            '%PDF-1.7\n%%EOF'.codeUnits,
            200,
            headers: {
              'content-type': 'application/pdf',
              'content-disposition': 'attachment; filename="uploads.pdf"',
            },
          );
        }
        expect(docType, 'EXCEL');
        return http.Response.bytes(
          [0x50, 0x4b, 0x03, 0x04],
          200,
          headers: {
            'content-type':
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'content-disposition': 'attachment; filename="uploads.xlsx"',
          },
        );
      }),
    );
    addTearDown(service.close);

    final pdf = await service.exportUploadedDocuments(
      user: user,
      branchId: '1',
      departmentId: '1',
      startDate: '2025-11-24T18:30:00.000Z',
      endDate: '2026-11-25T18:29:59.999Z',
      docType: 'PDF',
    );
    final excel = await service.exportUploadedDocuments(
      user: user,
      branchId: '1',
      departmentId: '1',
      startDate: '2025-11-24T18:30:00.000Z',
      endDate: '2026-11-25T18:29:59.999Z',
      docType: 'EXCEL',
    );

    expect(pdf.fileName, 'uploads.pdf');
    expect(pdf.mimeType, 'application/pdf');
    expect(excel.fileName, 'uploads.xlsx');
    expect(
      excel.mimeType,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    expect(requestedTypes, ['PDF', 'EXCEL']);
  });

  test('archive report actions request archived files for each flag', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final requestedFlags = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/Dms/jasper-report/archived-files');
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.url.queryParameters['actionType'], 'ARCHIVE');
        expect(request.url.queryParameters['employeeId'], '0');
        expect(request.url.queryParameters['branchId'], '0');
        expect(request.url.queryParameters['departmentId'], '0');
        expect(request.url.queryParameters['categoryId'], '0');
        final flag = request.url.queryParameters['flag']!;
        requestedFlags.add(flag);
        if (flag == 'E') {
          return http.Response.bytes(
            [0x50, 0x4B, 0x03, 0x04],
            200,
            headers: {
              'content-type':
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              'content-disposition': 'attachment; filename="archive.xlsx"',
            },
          );
        }
        return http.Response.bytes(
          '%PDF-1.7\n%%EOF'.codeUnits,
          200,
          headers: {'content-type': 'application/pdf'},
        );
      }),
    );
    addTearDown(service.close);

    await service.generateArchivedFilesReport(user: user, flag: 'D');
    await service.generateArchivedFilesReport(user: user, flag: 'P');
    final excel = await service.generateArchivedFilesReport(
      user: user,
      flag: 'E',
    );

    expect(excel.fileName, 'archive.xlsx');
    expect(
      excel.mimeType,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    expect(requestedFlags, ['D', 'P', 'E']);
  });

  test('download report filters load branch and category masters', () async {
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
        expect(request.method, 'GET');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        switch (request.url.path) {
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/CategoryMaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 4, 'categoryName': 'Finance'},
                ],
              }),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    final branches = await service.getAllBranches(user: user);
    final categories = await service.getAllCategories(user: user);

    expect(branches.single['branchName'], 'Main Branch');
    expect(categories.single['categoryName'], 'Finance');
  });

  test('employee report generation requests PDF and Excel files', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final requestedTypes = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/Dms/employee/report/filter');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, containsPair('docType', anyOf('PDF', 'Excel')));
        requestedTypes.add(body['docType'] as String);
        expect(body, {
          'departmentMasterBranchId': 1,
          'departmentMasterId': 7,
          'status': '',
          'startDate': '2026-02-18T18:30:00.000Z',
          'endDate': '2026-02-19T18:29:59.999Z',
          'docType': body['docType'],
        });
        final isPdf = body['docType'] == 'PDF';
        if (isPdf) {
          final fileBytes = '%PDF-1.7\n%%EOF'.codeUnits;
          return http.Response(
            jsonEncode({
              'response': {
                'fileName': 'Main_Branch_IT_Users_Report.pdf',
                'fileContent': base64.encode(fileBytes),
              },
              'status': 200,
              'message': 'success',
            }),
            200,
            headers: {'content-type': 'application/pdf'},
          );
        }
        return http.Response.bytes(
          [0x45, 0x78, 0x63, 0x65, 0x6c],
          200,
          headers: {'content-type': 'application/vnd.ms-excel'},
        );
      }),
    );
    addTearDown(service.close);

    final pdf = await service.generateEmployeeReport(
      user: user,
      branchId: '1',
      departmentId: '7',
      startDate: '2026-02-18T18:30:00.000Z',
      endDate: '2026-02-19T18:29:59.999Z',
      docType: 'PDF',
    );
    final excel = await service.generateEmployeeReport(
      user: user,
      branchId: '1',
      departmentId: '7',
      startDate: '2026-02-18T18:30:00.000Z',
      endDate: '2026-02-19T18:29:59.999Z',
      docType: 'Excel',
    );

    expect(pdf.fileName, 'Main_Branch_IT_Users_Report.pdf');
    expect(pdf.mimeType, 'application/pdf');
    expect(
      latin1.decode(pdf.bytes, allowInvalid: true),
      startsWith('%PDF-1.7'),
    );
    expect(excel.fileName, 'user_report.xls');
    expect(excel.mimeType, 'application/vnd.ms-excel');
    expect(requestedTypes, ['PDF', 'Excel']);
  });

  test('compare endpoint posts both selected file IDs', () async {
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
        expect(request.method, 'POST');
        expect(request.url.path, '/Dms/api/documents/compare');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(jsonDecode(request.body), {
          'firstFileId': '164',
          'secondFileId': '165',
        });
        return http.Response(
          jsonEncode({'similarity': 3.4, 'differences': []}),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final result = await service.compareDocuments(
      user: user,
      firstFileId: '164',
      secondFileId: '165',
    );

    expect(result['similarity'], 3.4);
  });

  test('document attachment view downloads the supplied file path', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final requestPaths = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        requestPaths.add(request.url.path);
        expect(
          requestPaths.last,
          isIn([
            '/Dms/api/documents/download/Main_Branch/IT/2021/Budget%20Allocation%20Report/1.0.0/file%20name.png',
            '/Dms/api/documents/download/Main_Branch/IT/2026/Annual_Report/1.00000000000003/123_Annual_Report_2026_1.00000000000003_20260119_110852242_1.png',
            '/Dms/api/documents/download/Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.pdf',
            '/Dms/api/documents/download/Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.pdf',
            '/Dms/api/documents/download/Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.pdf',
          ]),
        );
        expect(request.url.queryParameters['action'], 'view');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response.bytes([0x89, 0x50, 0x4e, 0x47], 200);
      }),
    );
    addTearDown(service.close);

    final bytes = await service.getDocumentAttachment(
      user: user,
      filePath:
          'Main_Branch/IT/2021/Budget Allocation Report/1.0.0/file name.png',
    );
    await service.getDocumentAttachment(
      user: user,
      filePath:
          'Main_Branch/IT/2026/Annual_Report/1.00000000000003/123_Annual_Report_2026_1.00000000000003_20260119_110852242_1.png',
    );
    await service.getDocumentAttachment(
      user: user,
      filePath: 'Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.pdf',
      action: 'view',
    );
    await service.getDocumentAttachment(
      user: user,
      filePath:
          '/Dms/api/documents/download/Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.pdf?action=download',
    );
    await service.getDocumentAttachment(
      user: user,
      filePath:
          'http://example.test/Dms/api/documents/download/Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.pdf',
    );

    expect(bytes, [0x89, 0x50, 0x4e, 0x47]);
    expect(requestPaths, hasLength(5));
  });

  test('QR search loads document details and its attachment', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        if (request.url.path == '/Dms/api/documents/read') {
          expect(request.method, 'POST');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data; boundary='),
          );
          expect(request.body, contains('name="file"'));
          expect(request.body, contains('filename="qr-code.png"'));
          return http.Response(jsonEncode({'documentId': '154'}), 200);
        }
        if (request.url.path == '/Dms/api/documents/findBy/154') {
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode({
              'fileNo': 'AFTGD180923',
              'title': 'HELLO',
              'subject': 'HELLO',
              'categoryMaster': {'name': 'Picture'},
              'uploadedDate': '19/11/2026',
              'uploadedBy': 'DEEVAN SINGH',
              'departmentName': 'IT',
              'branchName': 'Main Branch',
              'attachments': [
                {
                  'docName': 'AFT_Picture_2026_1.0.0.pdf',
                  'path':
                      'Main_Branch/IT/2026/Picture/1.0.0/AFT_Picture_2026_1.0.0.pdf',
                  'year': 2026,
                  'version': '1.0.0',
                  'approvedBy': 'raj.deewan@gmail.com',
                },
              ],
            }),
            200,
          );
        }
        expect(request.method, 'GET');
        expect(request.url.queryParameters['action'], 'download');
        expect(
          request.url.path,
          '/Dms/api/documents/download/Main_Branch/IT/2026/Picture/1.0.0/AFT_Picture_2026_1.0.0.pdf',
        );
        return http.Response.bytes([1, 2, 3], 200);
      }),
    );
    addTearDown(service.close);

    final qrResponse = await service.readQrCode(
      user: user,
      fileName: 'qr-code.png',
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    expect(qrResponse, {'documentId': '154'});
    final document = await service.findDocumentById(
      user: user,
      documentId: '154',
    );
    final attachment = document.attachments.single;
    final bytes = await service.getDocumentAttachment(
      user: user,
      filePath: attachment['path'] as String,
      action: 'download',
    );

    expect(document.fileNumber, 'AFTGD180923');
    expect(document.title, 'HELLO');
    expect(document.category, 'Picture');
    expect(document.attachments.single['version'], '1.0.0');
    expect(bytes, [1, 2, 3]);
  });

  test('pending detail parses attachment rows returned by its endpoint', () {
    final details = PendingDocumentDetail.fromJson([
      {
        'id': 201,
        'docName':
            'dfs_Budget_Allocation_Report_2021_2.0.0_20260710_101337991_1.jpeg',
        'path':
            'Main_Branch/IT/2021/Budget_Allocation_Report/2.0.0/dfs_Budget_Allocation_Report_2021_2.0.0_20260710_101337991_1.jpeg',
        'version': '2.0.0',
        'year': '2021',
        'createdOn': 1783658613369,
        'status': 'PENDING',
      },
    ]);

    expect(details.attachments, hasLength(1));
    expect(
      details.attachments.single['docName'],
      'dfs_Budget_Allocation_Report_2021_2.0.0_20260710_101337991_1.jpeg',
    );
    expect(details.attachments.single['path'], startsWith('Main_Branch/IT/'));

    final headerDetails = PendingDocumentDetail.fromJson({
      'id': 152,
      'title': 'ddffdf',
      'documentDetails': [
        {
          'documentDetailId': 201,
          'docName': 'attached-document.jpeg',
          'path': 'Main_Branch/IT/attached-document.jpeg',
          'version': '2.0.0',
          'year': '2021',
          'status': 'PENDING',
        },
      ],
    });
    expect(
      headerDetails.attachments.single['docName'],
      'attached-document.jpeg',
    );
    expect(headerDetails.documentDetailIds, [201]);
  });

  test('approval status supports rejection for every admin role', () async {
    final statuses = <String>[];
    final rejectionReasons = <String?>[];
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/Dms/api/documents/201/approval-status');
        statuses.add(request.url.queryParameters['status']!);
        rejectionReasons.add(request.url.queryParameters['rejectionReason']);
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(request.body, isEmpty);
        return http.Response('', 204);
      }),
    );
    addTearDown(service.close);

    const branchAdmin = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    await service.updateDocumentApprovalStatus(
      user: branchAdmin,
      documentId: '201',
      status: 'APPROVED',
    );

    for (final role in const [
      UserRole.systemAdmin,
      UserRole.branchAdmin,
      UserRole.departmentAdmin,
    ]) {
      await service.updateDocumentApprovalStatus(
        user: UserModel(
          email: 'person@example.com',
          name: 'Test User',
          role: role,
          id: 3,
          token: 'access-token',
          refreshToken: 'refresh-token',
          languageCode: 'en',
        ),
        documentId: '201',
        status: 'REJECTED',
        rejectionReason: 'NOT CORRECT',
      );
    }

    expect(statuses, ['APPROVED', 'REJECTED', 'REJECTED', 'REJECTED']);
    expect(rejectionReasons, [
      null,
      'NOT CORRECT',
      'NOT CORRECT',
      'NOT CORRECT',
    ]);
    await expectLater(
      service.updateDocumentApprovalStatus(
        user: branchAdmin,
        documentId: '201',
        status: 'REJECTED',
      ),
      throwsA(isA<ApiException>()),
    );
  });

  test('login posts entered credentials and parses the API user', () async {
    final service = ApiService(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          '${AppConstants.apiBaseUrl}${AppConstants.loginPath}',
        );
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload['email'], 'raj.deewan@gmail.com');
        expect(payload['password'], 'provided-by-user');
        expect(payload['deviceId'], AppConstants.deviceId);
        return http.Response(
          jsonEncode({
            'token': 'access-token',
            'refreshToken': 'refresh-token',
            'roles': 'BRANCH ADMIN',
            'currRoleId': 4,
            'name': 'DEEVAN SINGH',
            'id': 3,
            'languageCode': 'en',
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final user = await service.login(
      email: '  raj.deewan@gmail.com ',
      password: 'provided-by-user',
    );
    expect(user.email, 'raj.deewan@gmail.com');
    expect(user.role, UserRole.branchAdmin);
    expect(user.name, 'DEEVAN SINGH');
  });

  test('login retains an inactive account status', () async {
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'token': 'access-token',
            'refreshToken': 'refresh-token',
            'roles': 'USER',
            'id': 71,
            'isActive': false,
          }),
          200,
        ),
      ),
    );
    addTearDown(service.close);

    final user = await service.login(
      email: 'person@example.com',
      password: 'password',
    );

    expect(user.isActive, isFalse);
    expect(user.withRole(UserRole.user).isActive, isFalse);
  });

  test('employee status update sends the requested boolean', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 71,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final statuses = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.path, '/Dms/employee/updateStatus/71');
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(request.headers['deviceId'], AppConstants.deviceId);
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        statuses.add(request.body);
        return http.Response(
          jsonEncode({
            'message': 'Employee status updated successfully.',
            'success': true,
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    await service.updateEmployeeStatus(user: user, isActive: false);
    await service.updateEmployeeStatus(user: user, isActive: true);

    expect(statuses, ['false', 'true']);
  });

  test('login rejects an unsuccessful server response', () async {
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Invalid username or password'}),
          401,
        ),
      ),
    );
    addTearDown(service.close);

    expect(
      () => service.login(email: 'person@example.com', password: 'wrong'),
      throwsA(
        isA<ApiException>()
            .having(
              (error) => error.message,
              'message',
              'Invalid username or password',
            )
            .having((error) => error.statusCode, 'statusCode', 401),
      ),
    );
  });

  test('login rejects a success response without a recognized role', () async {
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'token': 'access-token',
            'refreshToken': 'refresh-token',
            'roles': 'UNKNOWN',
            'id': 42,
          }),
          200,
        ),
      ),
    );
    addTearDown(service.close);

    expect(
      () => service.login(email: 'person@example.com', password: 'password'),
      throwsA(isA<ApiException>()),
    );
  });

  test('login parses a JSON response wrapped in a JSON string', () async {
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode(
            jsonEncode({
              'token': 'access-token',
              'refreshToken': 'refresh-token',
              'roles': 'BRANCH ADMIN',
              'id': 3,
            }),
          ),
          200,
        ),
      ),
    );
    addTearDown(service.close);

    final user = await service.login(
      email: 'person@example.com',
      password: 'password',
    );
    expect(user.role, UserRole.branchAdmin);
  });

  test('login parses the XML AuthResponse returned by the server', () async {
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          '''<?xml version="1.0" encoding="UTF-8"?>
<AuthResponse>
  <token>access-token</token>
  <refreshToken>refresh-token</refreshToken>
  <message>OTP verified successfully.</message>
  <roles>BRANCH ADMIN</roles>
  <currRoleId>4</currRoleId>
  <name>DEEVAN SINGH</name>
  <id>3</id>
  <languageCode>en</languageCode>
</AuthResponse>''',
          200,
          headers: const {'content-type': 'application/xml;charset=UTF-8'},
        ),
      ),
    );
    addTearDown(service.close);

    final user = await service.login(
      email: 'raj.deewan@gmail.com',
      password: 'provided-by-user',
    );
    expect(user.email, 'raj.deewan@gmail.com');
    expect(user.name, 'DEEVAN SINGH');
    expect(user.role, UserRole.branchAdmin);
    expect(user.id, 3);
    expect(user.currentRoleId, 4);
    expect(user.token, 'access-token');
    expect(user.refreshToken, 'refresh-token');
  });

  test('login reports status and response details for non-JSON success', () {
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          '<html>Service unavailable</html>',
          502,
          headers: const {'content-type': 'text/html'},
        ),
      ),
    );
    addTearDown(service.close);

    expect(
      () => service.login(email: 'person@example.com', password: 'password'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          allOf(
            contains('HTTP 502'),
            contains('text/html'),
            contains('Service unavailable'),
          ),
        ),
      ),
    );
  });

  test('dashboard counts use employee ID and bearer access token', () async {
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
        expect(request.url.path, '/Dms/api/dashboard/getAllCount/3');
        expect(request.url.queryParameters['employeeId'], '3');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], isNotEmpty);
        expect(request.headers['deviceid'], AppConstants.deviceId);
        return http.Response(
          jsonEncode({
            'totalUsers': 17,
            'pendingUsers': '2',
            'totalDepartments': 5,
            'totalDocuments': 42,
            'pending': 6,
            'approved': 31,
            'rejected': 3,
            'trash': 2,
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final counts = await service.getDashboardCounts(user: user);
    expect(counts.count('totalUsers'), 17);
    expect(counts.count('pendingUsers'), 2);
    expect(counts.count('totalDocuments'), 42);
    expect(counts.count('approved'), 31);
    expect(counts.count('missingCount'), isNull);
  });

  test('archival dashboard loads only archival counts', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.url.path, '/Dms/p5/apis/counts');
        expect(request.method, 'GET');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        return http.Response(
          jsonEncode({'archivedDocuments': 12, 'expiredDocuments': 4}),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final counts = await service.getArchivalCounts(user: user);
    expect(counts['archivedDocuments'], 12);
    expect(counts['expiredDocuments'], 4);
  });

  test('archival policy loads policies and restores by document ID', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/retention-policy/findAllByFilter') {
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode({
              'response': [
                {'id': 57, 'name': 'Seven year retention', 'status': 'ACTIVE'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/p5/apis/restoreBulk/57') {
          expect(request.method, 'POST');
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          expect(request.body, 'null');
          return http.Response(
            'Your Policy Restore Request is Accepted',
            202,
            headers: {'content-type': 'application/json'},
          );
        }
        fail('Unexpected archival request: ${request.url}');
      }),
    );
    addTearDown(service.close);

    final policies = await service.getRetentionPolicies(user: user);
    expect(policies.single['name'], 'Seven year retention');
    await service.restoreArchivedDocument(user: user, documentId: 57);
  });

  test(
    'archival policy page loads masters and creates a retention policy',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.systemAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final service = ApiService(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/Dms/branchmaster/findAll':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'id': 1, 'branchName': 'Main Branch'},
                  ],
                }),
                200,
              );
            case '/Dms/DepartmentMaster/findAll':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'id': 2, 'departmentName': 'IT'},
                  ],
                }),
                200,
              );
            case '/Dms/CategoryMaster/findAll':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'id': 5, 'categoryName': 'Finance'},
                  ],
                }),
                200,
              );
            case '/Dms/retention-policy/findAll':
              expect(request.method, 'GET');
              return http.Response(
                jsonEncode({
                  'response': [
                    {
                      'id': 57,
                      'policyName': 'File retention',
                      'status': 'ACTIVE',
                    },
                  ],
                }),
                200,
              );
            case '/Dms/retention-policy/createNew':
              expect(request.method, 'POST');
              expect(jsonDecode(request.body), {
                'policyType': 'FILE_RETENTION',
                'description': 'ANY',
                'branchId': null,
                'categoryId': null,
                'departmentId': null,
                'fromdate': '2026-12-01T00:00:00',
                'isActive': true,
                'retentionDate': '2027-02-02',
                'retentionTime': '11:41:00',
                'todate': '2026-12-02T00:00:00',
              });
              return http.Response('{}', 200);
            default:
              fail('Unexpected policy request: ${request.url}');
          }
        }),
      );
      addTearDown(service.close);

      expect(await service.getAllBranches(user: user), isNotEmpty);
      expect(await service.getDepartments(user: user), isNotEmpty);
      expect(await service.getAllCategories(user: user), isNotEmpty);
      expect(await service.getAllRetentionPolicies(user: user), isNotEmpty);
      await service.createRetentionPolicy(
        user: user,
        policy: {
          'policyType': 'FILE_RETENTION',
          'description': 'ANY',
          'branchId': null,
          'categoryId': null,
          'departmentId': null,
          'fromdate': '2026-12-01T00:00:00',
          'isActive': true,
          'retentionDate': '2027-02-02',
          'retentionTime': '11:41:00',
          'todate': '2026-12-02T00:00:00',
        },
      );
    },
  );

  test('archival policy updates by ID and reloads policy list', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/retention-policy/updateNewPolicy/59') {
          expect(request.method, 'PUT');
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          expect(payload['id'], 59);
          expect(payload['description'], 'HEXY');
          expect(payload['fromdate'], '2026-12-03T00:00:00');
          expect(payload['todate'], '2026-12-04T00:00:00');
          expect(payload['retentionDate'], '2026-12-04');
          expect(payload['retentionTime'], '11:51:00');
          expect(payload['isActive'], true);
          return http.Response('{}', 200);
        }
        if (request.url.path == '/Dms/retention-policy/findAll') {
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode({
              'response': [
                {'id': 59, 'description': 'HEXY', 'isActive': true},
              ],
            }),
            200,
          );
        }
        fail('Unexpected policy update request: ${request.url}');
      }),
    );
    addTearDown(service.close);

    await service.updateRetentionPolicy(
      user: user,
      policyId: 59,
      policy: {
        'id': 59,
        'description': 'HEXY',
        'fromdate': '2026-12-03T00:00:00',
        'todate': '2026-12-04T00:00:00',
        'retentionDate': '2026-12-04',
        'retentionTime': '11:51:00',
        'isActive': true,
      },
    );
    expect(await service.getAllRetentionPolicies(user: user), isNotEmpty);
  });

  test('system admin dashboard graphs use API response data', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], isNotEmpty);
        expect(request.headers['deviceid'], AppConstants.deviceId);
        switch (request.url.path) {
          case '/Dms/api/documents/monthly-total':
            expect(
              request.url.queryParameters['startDate'],
              '2026-01-01 00:00:00',
            );
            return http.Response(
              jsonEncode({
                'months': ['JAN', 'FEB'],
                'approvedDocuments': [7, 2],
                'pendingDocuments': [1, 3],
                'rejectedDocuments': [0, 1],
              }),
              200,
            );
          case '/Dms/api/documents/top-file-types':
            return http.Response(
              jsonEncode([
                {'year': 2026, 'fileType': 'PDF Document', 'fileCount': 9},
                {'year': 2026, 'fileType': 'Image', 'fileCount': 4},
              ]),
              200,
            );
          case '/Dms/api/documents/top-branches-summary':
            return http.Response(
              jsonEncode({
                'branches': ['Main Branch'],
                'approvedDocuments': [5],
                'pendingDocuments': [2],
                'rejectedDocuments': [1],
              }),
              200,
            );
          case '/Dms/employee/status-count-by-year':
            return http.Response(
              jsonEncode([
                {
                  'year': 2026,
                  'activeCount': 8,
                  'inactiveCount': 2,
                  'pendingCount': 1,
                },
              ]),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    final data = await service.getDashboardGraphsData(user: user, year: 2026);
    expect(data.graphs.map((graph) => graph.title), [
      'Monthly documents',
      'Top branch documents, 2026',
      'Top file types, 2026',
      'Users Status, 2026',
    ]);
    expect(data.graphs.first.chartType, GraphChartType.bar);
    expect(data.graphs.first.labels, ['JAN', 'FEB']);
    expect(data.graphs.first.series.map((series) => series.name), [
      'Rejected',
      'Approved',
      'Pending',
    ]);
    expect(data.graphs.first.series[1].values, [7, 2]);
    expect(data.graphs[1].chartType, GraphChartType.line);
    expect(data.graphs[1].series.first.name, 'Rejected');
    expect(data.graphs[1].series.first.values, [1]);
    expect(data.graphs[2].chartType, GraphChartType.radar);
    expect(data.graphs[2].labels, ['PDF Document', 'Image']);
    expect(data.graphs[2].values, [9, 4]);
    expect(data.graphs[3].chartType, GraphChartType.doughnut);
    expect(data.graphs[3].labels, ['Active', 'Inactive', 'Pending']);
    expect(data.graphs[3].values, [8, 2, 1]);
    expect(data.availableYears, [2026]);
  });

  test('profile and notifications use employee APIs', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], isNotEmpty);
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        if (request.url.path == '/Dms/employee/findById/3') {
          return http.Response(
            jsonEncode({
              'id': 3,
              'employeeId': 'E026',
              'email': 'person@example.com',
              'name': 'Test User',
              'mobile': '1234567890',
              'branch': {'name': 'Main Branch'},
              'department': {'name': 'IT'},
              'role': {'role': 'USER'},
              'language': {'code': 'en'},
              'password': 'must-not-be-used',
            }),
            200,
          );
        }
        expect(request.url.path, '/Dms/notifications');
        expect(request.url.queryParameters['employeeId'], '3');
        return http.Response(
          jsonEncode({
            'response': [
              {
                'id': 101,
                'title': 'Document Shared',
                'message': 'A document was shared.',
                'createdOn': 1786966804985,
                'read': false,
                'type': 'DOCUMENT_SHARE',
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final profile = await service.getEmployeeProfile(user: user);
    expect(profile.employeeCode, 'E026');
    expect(profile.branchName, 'Main Branch');
    expect(profile.roleName, 'USER');
    expect(profile.languageCode, 'en');

    final notifications = await service.getNotifications(user: user);
    expect(notifications, hasLength(1));
    expect(notifications.single.title, 'Document Shared');
    expect(notifications.single.isRead, isFalse);
  });

  test('profile updates send only editable employee fields by GET', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/Dms/employee/update/profile');
        expect(request.url.queryParameters, {
          'id': '3',
          'employeeId': 'E026',
          'name': 'Updated User',
          'email': 'updated@example.com',
          'username': 'updated@example.com',
          'mobile': '9876543210',
          'deviceId': AppConstants.deviceId,
        });
        expect(request.url.queryParameters.containsKey('password'), isFalse);
        expect(request.body, isEmpty);
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response('', 200);
      }),
    );
    addTearDown(service.close);

    await service.updateEmployeeProfile(
      user: user,
      employeeCode: 'E026',
      name: 'Updated User',
      email: 'updated@example.com',
      mobile: '9876543210',
    );
  });

  test(
    'password change posts the signed-in email and password fields',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.user,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final service = ApiService(
        client: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/Dms/api/change-password');
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          expect(request.headers['authorization'], 'Bearer access-token');
          expect(request.headers['deviceId'], AppConstants.deviceId);
          expect(request.headers['content-type'], 'application/json');
          expect(jsonDecode(request.body), {
            'email': 'person@example.com',
            'currentPassword': 'old-test-password',
            'newPassword': 'new-test-password',
          });
          return http.Response(
            'Password changed successfully',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(service.close);

      await service.changePassword(
        user: user,
        currentPassword: 'old-test-password',
        newPassword: 'new-test-password',
      );
    },
  );

  test(
    'pending page APIs load departments, branch documents, notifications',
    () async {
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
          expect(request.headers['authorization'], isNotEmpty);
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          switch (request.url.path) {
            case '/Dms/DepartmentMaster/findAll':
              return http.Response(
                jsonEncode([
                  {'id': 5, 'name': 'Finance'},
                ]),
                200,
              );
            case '/Dms/api/documents/pendingByBranch/1/1':
              return http.Response(
                jsonEncode({
                  'response': [
                    {
                      'id': 152,
                      'fileNo': 'dfsf',
                      'documentName': 'Quarterly report.pdf',
                      'department': {'name': 'Finance'},
                      'uploadedBy': 'A. Sharma',
                      'fileSize': '2 MB',
                    },
                  ],
                }),
                200,
              );
            case '/Dms/api/documents/byDocumentHeader/152/PENDING':
              return http.Response(
                jsonEncode([
                  {
                    'branchDetails': {'branchName': 'Main Branch'},
                    'departmentMaster': {'departmentName': 'IT'},
                    'fileNo': 'dfsf',
                    'title': 'ddffdf',
                    'subject': 'ccfhfhg',
                    'documentCategory': {
                      'categoryName': 'Budget Allocation Report',
                    },
                    'uploadedDate': 1783658613369,
                    'uploadedBy': {'employeeName': 'DEEVAN SINGH'},
                    'qrCodeImage': 'data:image/png;base64,cXItY29kZQ==',
                    'attachments': [],
                    'uploadedDocumentList': [
                      {
                        'originalName': 'dfs_Budget_Allocation_Report_2021.pdf',
                        'fileYear': 2021,
                        'versionNo': '2.0',
                        'documentStatus': 'PENDING',
                      },
                    ],
                  },
                ]),
                200,
              );
            case '/Dms/api/documents/documents/download/qr/152':
              expect(request.headers['accept'], contains('image/png'));
              expect(request.headers['authorization'], 'Bearer access-token');
              expect(request.headers['deviceid'], AppConstants.deviceId);
              return http.Response.bytes(
                [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00],
                200,
                headers: const {'content-type': 'image/png'},
              );
            case '/Dms/notifications':
              expect(request.url.queryParameters['employeeId'], '3');
              return http.Response(
                jsonEncode({
                  'response': [
                    {
                      'id': 101,
                      'title': 'Review needed',
                      'message': 'A document is waiting for review.',
                      'read': false,
                    },
                  ],
                }),
                200,
              );
            default:
              fail('Unexpected API request: ${request.url}');
          }
        }),
      );
      addTearDown(service.close);

      final departments = await service.getDepartments(user: user);
      final documents = await service.getPendingDocuments(user: user);
      final notifications = await service.getNotifications(user: user);

      expect(departments.single['name'], 'Finance');
      expect(documents.single.id, 'dfsf');
      expect(documents.single.title, 'Quarterly report.pdf');
      expect(documents.single.department, 'Finance');
      expect(documents.single.owner, 'A. Sharma');
      expect(documents.single.fileType, 'PDF');
      expect(documents.single.headerId, '152');
      final details = await service.getPendingDocumentDetails(
        user: user,
        documentHeaderId: documents.single.headerId!,
      );
      expect(details.branch, 'Main Branch');
      expect(details.department, 'IT');
      expect(details.fileNumber, 'dfsf');
      expect(details.title, 'ddffdf');
      expect(details.subject, 'ccfhfhg');
      expect(details.category, 'Budget Allocation Report');
      expect(details.uploadedDate, '1783658613369');
      expect(details.uploadedBy, 'DEEVAN SINGH');
      expect(details.qrCode, 'data:image/png;base64,cXItY29kZQ==');
      expect(
        details.attachments.single['originalName'],
        'dfs_Budget_Allocation_Report_2021.pdf',
      );
      final qrBytes = await service.getPendingDocumentQrCode(
        user: user,
        documentHeaderId: '152',
      );
      expect(qrBytes, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00]);
      await expectLater(
        service.getPendingDocumentDetails(user: user, documentHeaderId: 'dfsf'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('numeric document header ID'),
          ),
        ),
      );
      expect(notifications.single.title, 'Review needed');
    },
  );

  test('translations save their fallback text for Hindi and Odia', () async {
    final translatedValues = {
      'hi|Showing 1 to 5 of 6 entries.':
          '6 में से 1 से 5 प्रविष्टियाँ दिखाई जा रही हैं।',
      'hi|REJECTED': 'अस्वीकृत',
      'or|Showing 1 to 5 of 6 entries.': '6ଟି ଏଣ୍ଟ୍ରି ମଧ୍ୟରୁ 1ରୁ 5 ଦେଖାଯାଉଛି ।',
    };
    final savedFallbacks = <Map<String, dynamic>>[];
    final service = ApiService(
      client: MockClient((request) async {
        if (request.url.host == 'api.mymemory.translated.net') {
          expect(request.url.path, '/get');
          final sourceText = request.url.queryParameters['q']!;
          final languageCode = request.url.queryParameters['langpair']!
              .split('|')
              .last;
          final translatedText = translatedValues['$languageCode|$sourceText']!;
          return http.Response(
            jsonEncode({
              'responseData': {'translatedText': translatedText},
              'responseStatus': 200,
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }

        expect(request.url.path, '/Dms/translate/saveFallback');
        expect(request.method, 'POST');
        expect(request.headers['content-type'], 'application/json');
        savedFallbacks.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{}', 200);
      }),
    );
    addTearDown(service.close);

    expect(
      await service.translateText(
        text: 'Showing 1 to 5 of 6 entries.',
        targetLanguage: 'hi',
      ),
      translatedValues['hi|Showing 1 to 5 of 6 entries.'],
    );
    expect(
      await service.translateText(text: 'REJECTED', targetLanguage: 'hi'),
      translatedValues['hi|REJECTED'],
    );
    expect(
      await service.translateText(
        text: 'Showing 1 to 5 of 6 entries.',
        targetLanguage: 'or',
      ),
      translatedValues['or|Showing 1 to 5 of 6 entries.'],
    );
    expect(savedFallbacks, [
      {
        'sourceText': 'Showing 1 to 5 of 6 entries.',
        'translatedText': translatedValues['hi|Showing 1 to 5 of 6 entries.'],
        'languageCode': 'hi',
      },
      {
        'sourceText': 'REJECTED',
        'translatedText': translatedValues['hi|REJECTED'],
        'languageCode': 'hi',
      },
      {
        'sourceText': 'Showing 1 to 5 of 6 entries.',
        'translatedText': translatedValues['or|Showing 1 to 5 of 6 entries.'],
        'languageCode': 'or',
      },
    ]);
  });

  test('active role lookup loads branch and department profile', () async {
    const user = UserModel(
      email: 'raj.deewan@gmail.com',
      name: 'DEEVAN SINGH',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.url.path, '/Dms/api/EmpRole/3/roles/active');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        expect(request.headers['authorization'], isNotEmpty);
        expect(request.headers.containsKey('deviceid'), isFalse);
        return http.Response(
          jsonEncode({
            'employeeId': 3,
            'employeeName': 'DEEVAN SINGH',
            'branchName': 'Main Branch',
            'departmentName': 'IT',
            'employeeRole': 'BRANCH ADMIN',
            'currentRoleId': 4,
            'roleNamesList': [
              'USER',
              'ADMIN',
              'BRANCH ADMIN',
              'DEPARTMENT ADMIN',
            ],
            'email': 'raj.deewan@gmail.com',
          }),
          200,
        );
      }),
    );
    addTearDown(service.close);

    final profile = await service.getActiveRole(user: user);
    expect(profile.role, UserRole.branchAdmin);
    expect(profile.currentRoleId, 4);
    expect(profile.branchName, 'Main Branch');
    expect(profile.departmentName, 'IT');
    expect(profile.availableRoles, [
      UserRole.user,
      UserRole.systemAdmin,
      UserRole.branchAdmin,
      UserRole.departmentAdmin,
    ]);

    final selectedProfile = profile.withRole(UserRole.departmentAdmin);
    expect(selectedProfile.role, UserRole.departmentAdmin);
    expect(selectedProfile.availableRoles, profile.availableRoles);
  });

  test(
    'role switch puts the target role and applies the server profile',
    () async {
      const user = UserModel(
        email: 'raj.deewan@gmail.com',
        name: 'DEEVAN SINGH',
        role: UserRole.user,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
        availableRoles: [
          UserRole.user,
          UserRole.branchAdmin,
          UserRole.departmentAdmin,
        ],
      );
      final service = ApiService(
        client: MockClient((request) async {
          expect(
            request.url.queryParameters['deviceId'],
            AppConstants.deviceId,
          );
          expect(request.headers['authorization'], 'Bearer access-token');
          if (request.url.path == '/Dms/employee/3/role/switch') {
            expect(request.method, 'PUT');
            expect(request.headers['content-type'], 'application/json');
            expect(request.headers['deviceid'], AppConstants.deviceId);
            expect(jsonDecode(request.body), {
              'targetRoleName': 'BRANCH ADMIN',
            });
            return http.Response(
              jsonEncode({
                'response': {
                  'id': 3,
                  'email': 'raj.deewan@gmail.com',
                  'name': 'DEEVAN SINGH',
                  'branch': {'name': 'Main Branch'},
                  'department': {'name': 'IT'},
                  'role': {'id': 4, 'role': 'BRANCH ADMIN'},
                },
                'status': 200,
                'message': 'success',
              }),
              200,
            );
          }
          expect(request.method, 'GET');
          expect(request.url.path, '/Dms/api/EmpRole/3/roles/active');
          return http.Response(
            jsonEncode({
              'employeeId': 3,
              'employeeName': 'DEEVAN SINGH',
              'branchName': 'Main Branch',
              'departmentName': 'IT',
              'employeeRole': 'BRANCH ADMIN',
              'currentRoleId': 4,
              'roleNamesList': ['USER', 'BRANCH ADMIN', 'DEPARTMENT ADMIN'],
              'email': 'raj.deewan@gmail.com',
            }),
            200,
          );
        }),
      );
      addTearDown(service.close);

      final switchedUser = await service.switchRole(
        user: user,
        targetRole: UserRole.branchAdmin,
      );
      expect(switchedUser.role, UserRole.branchAdmin);
      expect(switchedUser.currentRoleId, 4);
      expect(switchedUser.branchName, 'Main Branch');
      expect(switchedUser.departmentName, 'IT');
      expect(switchedUser.availableRoles, user.availableRoles);
    },
  );

  test(
    'role navigation parses and orders nested links for the active role',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.branchAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
        currentRoleId: 4,
      );
      final service = ApiService(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/Dms/dynamic-sidebar/getAllUrlByRoles/4');
          expect(request.headers['authorization'], 'Bearer access-token');
          return http.Response(
            jsonEncode({
              'response': [
                {
                  'appId': 'A14',
                  'name': 'Document',
                  'url': '#',
                  'serialNo': 2,
                  'children': [
                    {
                      'appId': 'A16',
                      'name': 'Approved',
                      'url': '/total-approved',
                      'serialNo': 2,
                      'children': [],
                    },
                    {
                      'appId': 'A15',
                      'name': 'Pending',
                      'url': '/approve-documents',
                      'serialNo': 1,
                      'children': [],
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(service.close);

      final menu = await service.getRoleNavigation(user: user);
      expect(menu.single.name, 'Document');
      expect(menu.single.children.map((item) => item.name), [
        'Pending',
        'Approved',
      ]);
    },
  );

  test('dashboard metrics map API field names by role', () {
    final counts = DashboardCounts.fromResponse({
      'totalUser': 33,
      'totalNullEmployeeType': 4,
      'totalBranches': 16,
      'totalRoles': 4,
      'totalCategories': 12,
      'totalFilesType': 51,
      'branchUser': 4,
      'nullRoleEmployeeCountForBranch': 0,
      'departmentUser': 5,
      'nullRoleEmployeeCountForDepartment': 0,
      'totalDepartment': 29,
      'departmentCountForBranch': 4,
      'totalDocument': 176,
      'pendingDocument': 176,
      'totalPendingDocuments': 89,
      'totalApprovedDocuments': 76,
      'totalRejectedDocuments': 11,
      'trashTotalDoc': 7,
      'trashTotalDocByBranch': 5,
      'totalDocumentsByDepartmentId': 56,
      'totalPendingDocumentsByDepartmentId': 27,
      'totalApprovedStatusDocByDepartmentId': 24,
      'totalRejectedStatusDocByDepartmentId': 5,
      'trashTotalDocByDepartment': 5,
      'totalDocumentsById': 56,
      'totalPendingDocumentsById': 27,
      'totalApprovedStatusDocById': 24,
      'totalRejectedStatusDocById': 5,
      'trashTotalDocByEmpId': 5,
    });
    const dashboardService = DashboardService();

    final system = dashboardService.metricsFor(UserRole.systemAdmin, counts);
    expect(system.map((metric) => metric.value).toList(), [
      33,
      4,
      16,
      29,
      4,
      12,
      51,
      176,
      89,
      76,
      11,
      7,
    ]);
    expect(system.map((metric) => metric.label).toList(), [
      'Total Users',
      'Total Pending Users',
      'Total Branches',
      'Total Departments',
      'Total Roles',
      'Total Categories',
      'Total File Types',
      'Total Documents',
      'Pending Documents',
      'Approved Documents',
      'Rejected Documents',
      'Trash Documents',
    ]);

    final branch = dashboardService.metricsFor(UserRole.branchAdmin, counts);
    expect(branch.map((metric) => metric.value).toList(), [
      4,
      0,
      4,
      176,
      89,
      76,
      11,
      5,
    ]);
    expect(
      branch.map((metric) => metric.label),
      isNot(contains('Total Branches')),
    );
    expect(
      branch.map((metric) => metric.label),
      isNot(contains('Total Roles')),
    );

    final department = dashboardService.metricsFor(
      UserRole.departmentAdmin,
      counts,
    );
    expect(department.map((metric) => metric.value).toList(), [
      5,
      0,
      56,
      27,
      24,
      5,
      5,
    ]);

    final employee = dashboardService.metricsFor(UserRole.user, counts);
    expect(employee.map((metric) => metric.value).toList(), [56, 27, 24, 5]);

    final statusGraph = dashboardService
        .graphsFor(UserRole.systemAdmin, counts)
        .single;
    expect(statusGraph.title, 'Document status distribution');
    expect(statusGraph.labels, ['Pending', 'Approved', 'Rejected', 'Trash']);
    expect(statusGraph.values, [89, 76, 11, 7]);
    expect(statusGraph.unit, 'Documents');
  });

  test('dashboard omits missing API metrics instead of inventing zeroes', () {
    final counts = DashboardCounts.fromResponse({'totalUser': 12});
    final metrics = const DashboardService().metricsFor(
      UserRole.systemAdmin,
      counts,
    );
    expect(metrics.map((metric) => metric.label), ['Total Users']);
    expect(
      const DashboardService().graphsFor(UserRole.systemAdmin, counts),
      isEmpty,
    );
  });

  test('password change does not accept an explicit API failure', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'message': 'Current password is incorrect.',
            'success': false,
          }),
          200,
        ),
      ),
    );
    addTearDown(service.close);

    expect(
      () => service.changePassword(
        user: user,
        currentPassword: 'wrong-test-password',
        newPassword: 'new-test-password',
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'Current password is incorrect.',
        ),
      ),
    );
  });

  test(
    'OCR department lookup treats an explicit no-documents 404 as empty',
    () async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.departmentAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final service = ApiService(
        client: MockClient((request) async {
          expect(request.url.path, '/Dms/api/documents/findByDepartmrntId/29');
          return http.Response(
            jsonEncode({'message': 'No documents found for Department ID: 29'}),
            404,
          );
        }),
      );
      addTearDown(service.close);

      expect(
        await service.getDocumentsByDepartmentId(
          user: user,
          departmentId: '29',
        ),
        isEmpty,
      );
    },
  );

  test('OCR department lookup still reports unrelated 404 errors', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.departmentAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(jsonEncode({'message': 'Not found'}), 404),
      ),
    );
    addTearDown(service.close);

    await expectLater(
      service.getDocumentsByDepartmentId(user: user, departmentId: '29'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          404,
        ),
      ),
    );
  });

  test('OCR loads department candidates and resolves details IDs', () async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.departmentAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(request.url.queryParameters['deviceId'], AppConstants.deviceId);
        if (request.url.path == '/Dms/api/documents/findByDepartmrntId/1') {
          return http.Response(
            jsonEncode({
              'response': [
                {
                  'mysql_original_id': 43,
                  'year': 2026,
                  'categoryMaster': {'id': 5, 'name': 'Finance'},
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/api/documents/findByDetailsId/21') {
          return http.Response(
            jsonEncode({
              'response': {
                'id': 168,
                'title': 'Annual report',
                'fileNo': 'AFTGD180924',
                'documentDetails': [
                  {
                    'id': 21,
                    'originalName': 'annual-report.pdf',
                    'filePath':
                        'Main_Branch/IT/2026/Annual_Report/v21/annual-report.pdf',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/api/documents/byDocumentHeader/168/ALL') {
          return http.Response(
            jsonEncode({
              'response': {
                'id': 168,
                'title': 'Annual report',
                'fileNo': 'AFTGD180924',
                'documentDetails': [
                  {
                    'id': 21,
                    'originalName': 'annual-report.pdf',
                    'filePath':
                        'Main_Branch/IT/2026/Annual_Report/v21/annual-report.pdf',
                  },
                ],
              },
            }),
            200,
          );
        }
        expect(
          request.url.path,
          '/Dms/api/documents/documents/download/qr/168',
        );
        return http.Response.bytes([
          0x89,
          0x50,
          0x4e,
          0x47,
          0x0d,
          0x0a,
          0x1a,
          0x0a,
        ], 200);
      }),
    );
    addTearDown(service.close);

    final documents = await service.getDocumentsByDepartmentId(
      user: user,
      departmentId: '1',
    );
    final detail = await service.findDocumentByDetailsId(
      user: user,
      detailsId: '21',
    );
    final allDetails = await service.getAllDocumentDetails(
      user: user,
      documentHeaderId: detail.headerId!,
    );
    final qrCode = await service.getDocumentQrCode(
      user: user,
      documentHeaderId: detail.headerId!,
    );

    expect(documents.single['mysql_original_id'], 43);
    expect(detail.headerId, '168');
    expect(detail.title, 'Annual report');
    expect(
      allDetails.attachments.single['filePath'],
      contains('annual-report.pdf'),
    );
    expect(qrCode.length, 8);
  });
}
