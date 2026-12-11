import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:aridocs/main.dart';
import 'package:aridocs/core/constants/app_colors.dart';
import 'package:aridocs/core/constants/app_constants.dart';
import 'package:aridocs/models/dashboard_model.dart';
import 'package:aridocs/models/document_model.dart';
import 'package:aridocs/models/user_model.dart';
import 'package:aridocs/navigation/app_shell.dart';
import 'package:aridocs/screens/admin/archival_screen.dart';
import 'package:aridocs/screens/audit/audit_form_screen.dart';
import 'package:aridocs/screens/auth/login_screen.dart';
import 'package:aridocs/screens/auth/splash_screen.dart';
import 'package:aridocs/screens/common/module_list_screen.dart';
import 'package:aridocs/screens/documents/approved/approved_documents_screen.dart';
import 'package:aridocs/screens/documents/compare/compare_documents_screen.dart';
import 'package:aridocs/screens/documents/duplicate/duplicate_documents_screen.dart';
import 'package:aridocs/screens/documents/document_browser.dart';
import 'package:aridocs/screens/documents/documents_screen.dart';
import 'package:aridocs/screens/documents/pending/pending_document_detail_screen.dart';
import 'package:aridocs/screens/documents/pending/pending_documents_screen.dart';
import 'package:aridocs/screens/documents/rejected/rejected_documents_screen.dart';
import 'package:aridocs/screens/documents/search/document_search_screen.dart';
import 'package:aridocs/screens/documents/search/ocr_search_screen.dart';
import 'package:aridocs/screens/documents/trash/trash_documents_screen.dart';
import 'package:aridocs/screens/documents/upload_documents_screen.dart';
import 'package:aridocs/screens/graph_details/graph_detail_screen.dart';
import 'package:aridocs/screens/legal/legal_documents_screen.dart';
import 'package:aridocs/screens/reports/archive_reports_screen.dart';
import 'package:aridocs/screens/reports/download_reports_screen.dart';
import 'package:aridocs/screens/reports/retry_reports_screen.dart';
import 'package:aridocs/screens/reports/trash_reports_screen.dart';
import 'package:aridocs/screens/reports/upload_reports_screen.dart';
import 'package:aridocs/screens/reports/reports_screen.dart';
import 'package:aridocs/screens/reports/user_reports_screen.dart';
import 'package:aridocs/screens/settings/profile_screen.dart';
import 'package:aridocs/screens/settings/change_password_screen.dart';
import 'package:aridocs/screens/users/users_management_screen.dart';
import 'package:aridocs/services/api/api_service.dart';
import 'package:aridocs/services/credential_store.dart';
import 'package:aridocs/services/dashboard_service.dart';
import 'package:aridocs/services/ocr_search_service.dart';
import 'package:aridocs/widgets/charts/document_chart.dart';
import 'package:aridocs/widgets/common/chatbot_overlay.dart';
import 'package:aridocs/widgets/common/centered_feedback.dart';
import 'package:aridocs/widgets/common/dms_app_bar.dart';
import 'package:aridocs/widgets/common/page_header.dart';
import 'package:aridocs/widgets/common/stat_card.dart';
import 'package:aridocs/widgets/dashboard/dashboard_content.dart';
import 'package:aridocs/widgets/dashboard/dashboard_header.dart';
import 'package:aridocs/widgets/dashboard/numbers_dashboard.dart';
import 'package:aridocs/widgets/report_action_buttons.dart';

class _MemoryCredentialStore implements CredentialStore {
  _MemoryCredentialStore([this.credentials]);

  SavedCredentials? credentials;

  @override
  Future<void> clear() async {
    credentials = null;
  }

  @override
  Future<SavedCredentials?> read() async => credentials;

  @override
  Future<void> save(SavedCredentials value) async {
    credentials = value;
  }
}

LoginScreen _testLoginScreen({ApiService? apiService}) => LoginScreen(
  apiService: apiService,
  credentialStore: _MemoryCredentialStore(),
);

Future<void> _submitLoginForm(WidgetTester tester) async {
  final captchaFinder = find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        RegExp(r'^[A-Z2-9]( [A-Z2-9]){5}$').hasMatch(widget.data ?? ''),
  );
  final captcha = tester.widget<Text>(captchaFinder).data!.replaceAll(' ', '');
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'person@example.com');
  await tester.enterText(fields.at(1), 'password');
  await tester.enterText(fields.at(2), captcha);
  await tester.ensureVisible(find.text('Login'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Login'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('centered feedback is shown at the center of the phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    showCenteredFeedback(context, message: 'Saved.'),
                child: const Text('Show feedback'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show feedback'));
    await tester.pump();

    expect(tester.getCenter(find.text('Saved.')).dy, closeTo(400, 2));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Saved.'), findsNothing);
  });

  test('parseFileName extracts display name, version, date, and extension', () {
    final parsed = parseFileName(
      'AGT_Annual_Report_2026_1.2_20260709_122825717_2.jpeg',
    );

    expect(parsed.displayName, 'AGT Annual Report');
    expect(parsed.version, '1.2');
    expect(parsed.year, '2026');
    expect(parsed.date, DateTime(2026, 7, 9));
    expect(parsed.extension, 'jpeg');

    final legacyVersion = parseFileName(
      'AGT_Receipt_2024_L2.06_20260113_162917591_3.png',
    );
    expect(legacyVersion.year, '2024');
    expect(legacyVersion.version, 'L2.06');
  });

  testWidgets('module list uses shared header and compact clamped scrolling', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ModuleListScreen(
          title: 'Workflow & Controls',
          description: 'Approval stages',
          items: ['Review'],
        ),
      ),
    );

    expect(find.byType(DmsAppBar), findsOneWidget);
    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.padding, const EdgeInsets.fromLTRB(12, 0, 12, 12));
    expect(list.physics, isA<ClampingScrollPhysics>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('document card shows latest file and opens all versions', (
    WidgetTester tester,
  ) async {
    final document = DocumentModel(
      id: 'F-12',
      title: 'Annual Report',
      fileType: 'JPEG',
      owner: 'A. Sharma',
      department: 'Finance',
      updatedAt: DateTime(2026, 7, 9),
      status: DocumentStatus.approved,
      attachments: const [
        {'fileName': 'AGT_Annual_Report_2026_1.1_20260701_122825717_1.jpeg'},
        {'fileName': 'AGT_Annual_Report_2026_1.2_20260709_122825717_2.jpeg'},
        {'fileName': 'AGT_Annual_Report_2026_1.0_20260620_122825717_3.pdf'},
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentBrowserScreen(
            title: 'Documents',
            documents: [document],
          ),
        ),
      ),
    );

    expect(find.text('File No. F-12 • Finance'), findsOneWidget);
    expect(find.textContaining('By: A. Sharma'), findsOneWidget);
    expect(find.textContaining('+2 more versions'), findsOneWidget);
    await tester.tap(find.textContaining('+2 more versions'));
    await tester.pumpAndSettle();
    expect(find.text('File versions'), findsOneWidget);
    expect(find.textContaining('Version 1.2'), findsOneWidget);
    expect(find.textContaining('Version 1.1'), findsOneWidget);
    expect(find.textContaining('Version 1.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile document filters and status chip stay aligned', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final document = DocumentModel(
      id: 'F-13',
      title: 'Quarterly Review',
      fileType: 'PDF',
      owner: 'A. Sharma',
      department: 'Finance',
      branch: 'North Branch',
      updatedAt: DateTime(2026, 7, 9),
      status: DocumentStatus.pending,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentBrowserScreen(
            title: 'Documents',
            documents: [document],
            branchOptions: const ['North Branch', 'South Branch'],
            departmentOptions: const ['Finance', 'IT'],
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('branch-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('department-filter')), findsOneWidget);
    expect(find.text('Quarterly Review'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    final titleCenter = tester.getCenter(find.text('Quarterly Review'));
    final statusCenter = tester.getCenter(find.text('Pending'));
    expect((titleCenter.dy - statusCenter.dy).abs(), lessThan(8));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(603, 900);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentBrowserScreen(
            title: 'Documents',
            documents: [document],
            branchOptions: const ['North Branch', 'South Branch'],
            departmentOptions: const ['Finance', 'IT'],
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('branch-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('department-filter')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'explicit document search shows only branch, department, Search',
    (WidgetTester tester) async {
      final documents = [
        DocumentModel(
          id: 'F-1001',
          title: 'North report',
          fileType: 'PDF',
          owner: 'A. Sharma',
          department: 'Finance',
          branch: 'North Branch',
          subject: 'North planning',
          category: 'Operations',
          updatedAt: DateTime(2026, 7, 9),
          status: DocumentStatus.rejected,
        ),
        DocumentModel(
          id: 'F-2001',
          title: 'South report',
          fileType: 'DOCX',
          owner: 'B. Sharma',
          department: 'IT',
          branch: 'South Branch',
          subject: 'South budget statement',
          category: 'Finance',
          updatedAt: DateTime(2026, 7, 9),
          status: DocumentStatus.rejected,
          pendingFileNames: const ['south-attachment.pdf'],
        ),
      ];
      String? searchedBranch;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DocumentBrowserScreen(
              title: 'Rejected Documents',
              status: DocumentStatus.rejected,
              documents: documents,
              branchOptions: const ['North Branch', 'South Branch'],
              departmentOptions: const ['Finance', 'IT'],
              showTextSearch: true,
              showFileTypeFilter: false,
              showSearchButton: true,
              onSearch: (branch, _) async => searchedBranch = branch,
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('document-search-field')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('file-type-filter')), findsNothing);
      expect(find.byKey(const ValueKey('file-name-filter')), findsNothing);
      expect(find.byKey(const ValueKey('branch-filter')), findsOneWidget);
      expect(find.byKey(const ValueKey('department-filter')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('document-filter-search')),
        findsOneWidget,
      );
      expect(find.text('North report'), findsOneWidget);
      expect(find.text('South report'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('document-search-field')),
        'south-attachment.pdf',
      );
      await tester.pumpAndSettle();
      expect(find.text('North report'), findsNothing);
      expect(find.text('South report'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('document-search-field')),
        '',
      );
      await tester.pumpAndSettle();
      expect(find.text('North report'), findsOneWidget);

      for (final (query, expectedTitle) in const [
        ('F-1001', 'North report'),
        ('North planning', 'North report'),
        ('Operations', 'North report'),
        ('budget statement', 'South report'),
      ]) {
        await tester.enterText(
          find.byKey(const ValueKey('document-search-field')),
          query,
        );
        await tester.pumpAndSettle();
        expect(find.text(expectedTitle), findsOneWidget);
        expect(
          find.text(
            expectedTitle == 'North report' ? 'South report' : 'North report',
          ),
          findsNothing,
        );
      }
      await tester.enterText(
        find.byKey(const ValueKey('document-search-field')),
        '',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('South Branch').last);
      await tester.pumpAndSettle();
      expect(find.text('North report'), findsOneWidget);
      expect(find.text('South report'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('document-filter-search')));
      await tester.pumpAndSettle();

      expect(searchedBranch, 'South Branch');
      expect(find.text('North report'), findsNothing);
      expect(find.text('South report'), findsOneWidget);
    },
  );

  testWidgets('mobile document search filters fit in a compact panel', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentBrowserScreen(
            title: 'Pending Documents',
            status: DocumentStatus.pending,
            documents: const [],
            branchOptions: const ['North Branch', 'South Branch'],
            departmentOptions: const ['Finance', 'IT'],
            showFileNameFilter: true,
          ),
        ),
      ),
    );

    final header = tester.getSize(
      find.byKey(const ValueKey('document-compact-header')),
    );
    final filterPanel = tester.getSize(
      find.byKey(const ValueKey('document-filters')),
    );
    final searchRect = tester.getRect(find.byType(TextField));
    final searchField = tester.widget<TextField>(
      find.byKey(const ValueKey('document-search-field')),
    );
    final fileTypeRect = tester.getRect(
      find.byKey(const ValueKey('file-type-filter')),
    );
    final fileNameRect = tester.getRect(
      find.byKey(const ValueKey('file-name-filter')),
    );
    final branchRect = tester.getRect(
      find.byKey(const ValueKey('branch-filter')),
    );

    expect(header.height, inInclusiveRange(60, 100));
    expect(filterPanel.height, lessThan(260));
    final headerTitle = tester.widget<Text>(find.text('Pending Documents'));
    expect(headerTitle.style?.color, Colors.white);
    final sharedHeader = tester.widget<PageHeader>(
      find.byKey(const ValueKey('document-compact-header')),
    );
    expect(sharedHeader.title, 'Pending Documents');
    expect(sharedHeader.compact, isTrue);
    final outerFilterPadding = tester.widget<Padding>(
      find.ancestor(
        of: find.byKey(const ValueKey('document-filters')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Padding &&
              widget.padding == const EdgeInsets.fromLTRB(12, 8, 12, 16),
        ),
      ),
    );
    expect(
      outerFilterPadding.padding,
      const EdgeInsets.fromLTRB(12, 8, 12, 16),
    );
    expect(
      searchField.decoration?.contentPadding,
      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    );
    expect(fileTypeRect.top - searchRect.bottom, 12);
    expect(branchRect.top - fileNameRect.bottom, 12);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wider document filters have consistent row spacing', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentBrowserScreen(
            title: 'Pending Documents',
            documents: const [],
            branchOptions: const ['North Branch', 'South Branch'],
            departmentOptions: const ['Finance', 'IT'],
            showFileNameFilter: true,
          ),
        ),
      ),
    );

    final fileNameRect = tester.getRect(
      find.byKey(const ValueKey('file-name-filter')),
    );
    final fileTypeRect = tester.getRect(
      find.byKey(const ValueKey('file-type-filter')),
    );
    final branchRect = tester.getRect(
      find.byKey(const ValueKey('branch-filter')),
    );

    expect(fileNameRect.top - fileTypeRect.bottom, 12);
    expect(branchRect.top - fileNameRect.bottom, 12);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending count moves into the app header', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
        if (request.url.path == '/Dms/employee/findById/3') {
          return http.Response(
            jsonEncode({
              'id': 3,
              'name': 'Test User',
              'branchName': 'Main Branch',
              'departmentName': 'IT',
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'response': []}), 200);
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PendingDocumentsScreen(user: user, apiService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending Documents'), findsOneWidget);
    expect(find.text('Pending: 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('document-compact-header')), findsNothing);
    expect(find.byKey(const ValueKey('document-filters')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('System Admin pending departments follow the selected branch', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final requestedPaths = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        requestedPaths.add(request.url.path);
        switch (request.url.path) {
          case '/Dms/employee/findById/3':
            return http.Response(jsonEncode({'id': 3}), 200);
          case '/Dms/branchmaster/findActiveRole':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                  {'id': 2, 'branchName': 'Other Branch'},
                ],
              }),
              200,
            );
          case '/Dms/notifications':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/documents/pendingByBranch/1/1':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(
              jsonEncode([
                {'id': 11, 'name': 'IT'},
                {'id': 12, 'name': 'HR'},
              ]),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/2':
            return http.Response(
              jsonEncode([
                {'id': 21, 'name': 'Finance'},
              ]),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PendingDocumentsScreen(user: user, apiService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestedPaths, isNot(contains('/Dms/DepartmentMaster/findAll')));
    expect(find.byKey(const ValueKey('department-filter')), findsOneWidget);
    final initialDepartmentFilter = tester
        .widget<DropdownButtonFormField<String>>(
          find.byKey(const ValueKey('department-filter')),
        );
    expect(initialDepartmentFilter.onChanged, isNull);
    expect(initialDepartmentFilter.decoration.enabled, isFalse);
    expect(
      initialDepartmentFilter.decoration.fillColor,
      const Color(0xFFE5E7EB),
    );
    final branchPicker = find.byKey(const ValueKey('branch-filter'));
    final branchMenu = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: branchPicker,
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(branchMenu.menuMaxHeight, 320);
    expect(branchMenu.borderRadius, BorderRadius.circular(12));
    expect(branchMenu.itemHeight, 48);

    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Branch').last);
    await tester.pumpAndSettle();
    expect(requestedPaths, contains('/Dms/DepartmentMaster/findByBranch/1'));
    expect(
      requestedPaths,
      isNot(contains('/Dms/DepartmentMaster/findByBranch/2')),
    );

    final selectedBranchDepartmentFilter = tester
        .widget<DropdownButtonFormField<String>>(
          find.byKey(const ValueKey('department-filter')),
        );
    expect(selectedBranchDepartmentFilter.onChanged, isNotNull);
    expect(selectedBranchDepartmentFilter.decoration.enabled, isTrue);
    await tester.tap(find.byKey(const ValueKey('department-filter')));
    await tester.pumpAndSettle();
    expect(find.text('IT'), findsOneWidget);
    expect(find.text('HR'), findsOneWidget);
    expect(find.text('Finance'), findsNothing);
    await tester.tap(find.text('IT').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other Branch').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('department-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('IT'), findsNothing);
    expect(find.text('HR'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending attachment View fetches and previews the file', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    const filePath = 'Main_Branch/IT/2026/Resumes/1.0.0/prakamya_ai-1.png';
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l0sAAAAASUVORK5CYII=',
    );
    Uri? attachmentRequestUri;
    final service = ApiService(
      client: MockClient((request) async {
        if (request.url.path ==
            '/Dms/api/documents/byDocumentHeader/168/PENDING') {
          return http.Response(
            jsonEncode({
              'documentHeaderId': 168,
              'documentDetails': [
                {
                  'id': 212,
                  'fileName': 'prakamya_ai-1.png',
                  'filePath': 'phone-local-path/prakamya_ai-1.png',
                  'path': filePath,
                  'status': 'PENDING',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/api/documents/download/$filePath') {
          attachmentRequestUri = request.url;
          return http.Response.bytes(pngBytes, 200);
        }
        return http.Response(jsonEncode({'response': []}), 200);
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PendingDocumentDetailScreen(
          user: user,
          document: DocumentModel(
            id: '168',
            title: 'Resume',
            fileType: 'PNG',
            owner: 'Test User',
            department: 'IT',
            category: 'Resumes',
            subject: 'Hiring',
            updatedAt: DateTime(2026),
            status: DocumentStatus.pending,
            headerId: '168',
          ),
          documentHeaderId: '168',
          apiService: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final viewButton = find.byKey(
      const ValueKey('view-attachment-212'),
      skipOffstage: false,
    );
    expect(viewButton, findsOneWidget);
    tester.widget<OutlinedButton>(viewButton).onPressed!();
    await tester.pumpAndSettle();

    expect(attachmentRequestUri?.path, '/Dms/api/documents/download/$filePath');
    expect(attachmentRequestUri?.queryParameters['action'], 'view');
    expect(find.byType(Image), findsWidgets);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('prakamya_ai-1.png'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('prakamya_ai-1.png'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Resumes'), findsOneWidget);
    expect(find.text('Year: 2026'), findsOneWidget);
    expect(find.text('Version: 1.0.0'), findsOneWidget);
    final viewButtonRect = tester.getRect(
      find.byKey(const ValueKey('view-attachment-212')),
    );
    final rejectButtonRect = tester.getRect(
      find.byKey(const ValueKey('reject-attachment-212')),
    );
    expect(
      rejectButtonRect.top - viewButtonRect.bottom,
      greaterThanOrEqualTo(8),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('OCR search loads department IDs and opens the matched details', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.departmentAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'email': 'person@example.com',
                'employeeRole': 'DEPARTMENT ADMIN',
                'currentRoleId': 4,
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'id': 3,
                'email': 'person@example.com',
                'name': 'Test User',
                'departmentId': 1,
                'departmentName': 'IT',
              }),
              200,
            );
          case '/Dms/YearMaster/findActiveYear':
            return http.Response(
              jsonEncode({
                'response': [
                  {'year': 2026},
                ],
              }),
              200,
            );
          case '/Dms/CategoryMaster/findActiveCategory':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 5, 'categoryName': 'Finance'},
                ],
              }),
              200,
            );
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(
              jsonEncode({'totalPendingDocumentsByDepartmentId': 2}),
              200,
            );
          case '/Dms/api/documents/getAllDocument':
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 43,
                    'title': 'Annual Report',
                    'fileNo': 'AFTGD180924',
                    'subject': 'Bidar annual report',
                    'branchName': 'Main Branch',
                    'departmentName': 'IT',
                    'year': 2026,
                    'categoryMaster': {'id': 5, 'name': 'Finance'},
                    'status': 'PENDING',
                    'createdAt': '2026-11-30',
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/findByDepartmrntId/1':
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 168,
                    'title': 'Annual Report',
                    'fileNo': 'AFTGD180924',
                    'subject': 'Bidar annual report',
                    'branchName': 'Main Branch',
                    'departmentName': 'IT',
                    'year': 2026,
                    'categoryMaster': {'id': 5, 'name': 'Finance'},
                    'status': 'PENDING',
                    'createdAt': '2026-11-30',
                    'documentDetails': [
                      {'id': 43},
                    ],
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/findByDetailsId/212':
            return http.Response(
              jsonEncode({
                'response': {
                  'id': 168,
                  'title': 'Annual Report',
                  'fileNo': 'AFTGD180924',
                  'documentDetails': [
                    {
                      'id': 212,
                      'originalName':
                          'AFT_Property_2026_1.0.0_20261130_145526348_1.pdf',
                      'filePath':
                          'Main_Branch/IT/2026/Property/1.0.0/AFT_Property_2026_1.0.0_20261130_145526348_1.pdf',
                    },
                  ],
                },
              }),
              200,
            );
          case '/Dms/api/documents/byDocumentHeader/168/ALL':
            return http.Response(
              jsonEncode({
                'response': {
                  'id': 168,
                  'title': 'Annual Report',
                  'fileNo': 'AFTGD180924',
                  'documentDetails': [
                    {
                      'id': 212,
                      'originalName':
                          'AFT_Property_2026_1.0.0_20261130_145526348_1.pdf',
                      'filePath':
                          'Main_Branch/IT/2026/Property/1.0.0/AFT_Property_2026_1.0.0_20261130_145526348_1.pdf',
                    },
                  ],
                },
              }),
              200,
            );
          case '/Dms/api/documents/documents/download/qr/168':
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
          default:
            fail('Unexpected OCR API request: ${request.url}');
        }
      }),
    );
    var ocrSearchCalled = false;
    final ocrSearchService = OcrSearchService(
      client: MockClient((request) async {
        ocrSearchCalled = true;
        expect(request.method, 'POST');
        expect(request.url.path, '/search/selected');
        expect(jsonDecode(request.body), {
          'query': 'bidar',
          'mysql_original_id': [43],
        });
        return http.Response(
          jsonEncode({
            'query': 'BIDAR',
            'id': [43, 44, 212],
            'matching_files': [
              {
                'mysql_original_id': 212,
                'file_name': 'AFT_Property_2026_1.0.0_20261130_145526348_1.pdf',
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(apiService.close);
    addTearDown(ocrSearchService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: OcrSearchScreen(
          user: user,
          apiService: apiService,
          ocrSearchService: ocrSearchService,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final searchCard = find.ancestor(
      of: find.text('Search Documents'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(
        of: searchCard,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Padding &&
              widget.padding == const EdgeInsets.only(bottom: 12),
        ),
      ),
      findsNWidgets(5),
    );
    final ocrQuery = find.byKey(const ValueKey('ocr-search-query'));
    await tester.enterText(ocrQuery, 'bidar');
    expect(tester.widget<TextField>(ocrQuery).controller?.text, 'bidar');
    await tester.ensureVisible(find.text('Search in Documents'));
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Search in Documents'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Search in Documents'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.textContaining('Documents ('), findsNothing);
    expect(find.text('File Year').first, findsOneWidget);
    expect(find.text('Status').first, findsOneWidget);
    expect(ocrSearchCalled, isTrue);
    final resultFinder = find.text(
      'AFT_Property_2026_1.0.0_20261130_145526348_1.pdf',
    );
    final resultRect = tester.getRect(resultFinder.first);
    expect(resultRect.top, greaterThanOrEqualTo(0));
    expect(
      resultRect.bottom,
      lessThan(tester.view.physicalSize.height / tester.view.devicePixelRatio),
    );
    await tester.tap(resultFinder.first);
    await tester.pumpAndSettle();

    expect(find.text('AFTGD180924'), findsOneWidget);
    expect(find.text('QR Code'), findsOneWidget);
    expect(find.text('Files and versions'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'OCR search shows an empty state when department has no documents',
    (WidgetTester tester) async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.departmentAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final apiService = ApiService(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/Dms/api/EmpRole/3/roles/active':
              return http.Response(
                jsonEncode({
                  'employeeId': 3,
                  'email': 'person@example.com',
                  'employeeRole': 'DEPARTMENT ADMIN',
                  'currentRoleId': 4,
                }),
                200,
              );
            case '/Dms/employee/findById/3':
              return http.Response(
                jsonEncode({
                  'id': 3,
                  'email': 'person@example.com',
                  'name': 'Test User',
                  'departmentId': 29,
                  'departmentName': 'IT',
                }),
                200,
              );
            case '/Dms/YearMaster/findActiveYear':
            case '/Dms/CategoryMaster/findActiveCategory':
              return http.Response(jsonEncode({'response': []}), 200);
            case '/Dms/api/dashboard/getAllCount/3':
              return http.Response(
                jsonEncode({'totalPendingDocuments': 0}),
                200,
              );
            case '/Dms/api/documents/getAllDocument':
              return http.Response(jsonEncode({'response': []}), 200);
            case '/Dms/api/documents/findByDepartmrntId/29':
              return http.Response(
                jsonEncode({
                  'message': 'No documents found for Department ID: 29',
                }),
                404,
              );
            default:
              fail('Unexpected OCR API request: ${request.url}');
          }
        }),
      );
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: OcrSearchScreen(user: user, apiService: apiService),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No documents are available in the selected scope for OCR search.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Search in Documents'),
            )
            .onPressed,
        isNull,
      );
      await tester.scrollUntilVisible(
        find.text('No documents are available in the selected scope.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No documents are available in the selected scope.'),
        findsOneWidget,
      );
      expect(find.text('Search in Documents'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('document groups follow the active role sidebar and navigate', (
    WidgetTester tester,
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
        expect(request.url.path, '/Dms/api/documents/approvedByEmp');
        return http.Response(jsonEncode({'response': []}), 200);
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentsScreen(
            user: user,
            apiService: service,
            allowedMenuUrls: const {'/total-approved'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('documents-group-documents')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('documents-group-ocr-search')),
      findsOneWidget,
    );
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Pending'), findsNothing);
    expect(find.text('Upload document'), findsNothing);
    expect(find.text('OCR Search'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Approved'));
    await tester.pumpAndSettle();

    expect(find.text('Approved Documents'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('document hub matches the requested option order', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentsScreen(
            user: user,
            apiService: service,
            allowedMenuUrls: const {
              '/approve-documents',
              '/total-approved',
              '/total-rejected',
              '/trash-documents',
              '/filecompare',
              '/duplicate-files',
              '/search',
              '/searchbyscan',
              '/bradminocr',
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final optionOrder = [
      'Pending',
      'Approved',
      'Rejected',
      'Trash',
      'Compare',
      'Duplicate File',
      'OCR & Search',
      'Search',
      'QR Search',
      'OCR Search',
    ];
    for (var index = 0; index < optionOrder.length - 1; index++) {
      expect(
        tester.getTopLeft(find.text(optionOrder[index])).dy,
        lessThan(tester.getTopLeft(find.text(optionOrder[index + 1])).dy),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('document search loads role filters and posts metadata', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final departmentBranchIds = <String>[];
    final service = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeRole': 'BRANCH ADMIN',
                'branchName': 'Main Branch',
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'id': 3,
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'id': 1, 'name': 'Main Branch'},
                'department': {'id': 10, 'name': 'IT'},
              }),
              200,
            );
          case '/Dms/YearMaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 2026, 'yearName': '2026'},
                ],
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                  {'id': 2, 'branchName': 'North'},
                ],
              }),
              200,
            );
          case '/Dms/CategoryMaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 4, 'categoryName': 'General'},
                ],
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            departmentBranchIds.add('1');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 10, 'departmentName': 'IT'},
                ],
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/2':
            departmentBranchIds.add('2');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 20, 'departmentName': 'HR'},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/search':
            expect(request.method, 'POST');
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
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: DocumentSearchScreen(user: user, apiService: service),
      ),
    );
    await tester.pumpAndSettle();

    final branchField = find.byKey(const ValueKey('document-search-branch'));
    final initialBranch = tester.widget<DropdownButtonFormField<int?>>(
      branchField,
    );
    expect(initialBranch.initialValue, 1);
    expect(departmentBranchIds, ['1']);

    await tester.tap(branchField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All Branches'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<int?>>(
            find.byKey(const ValueKey('document-search-department')),
          )
          .decoration
          .enabled,
      isFalse,
    );

    await tester.tap(branchField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('North').last);
    await tester.pumpAndSettle();
    expect(departmentBranchIds, ['1', '2']);

    await tester.tap(find.byKey(const ValueKey('document-search-department')));
    await tester.pumpAndSettle();
    expect(find.text('HR'), findsOneWidget);
    await tester.tap(find.text('HR').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-search-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('General').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-search-year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('document-search-file-no')),
      'F-9',
    );
    await tester.enterText(
      find.byKey(const ValueKey('document-search-title')),
      'Annual report',
    );
    await tester.enterText(
      find.byKey(const ValueKey('document-search-subject')),
      'Budget',
    );
    await tester.enterText(
      find.byKey(const ValueKey('document-search-version')),
      '2.1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('document-search-metadata-key-0')),
      'bidar',
    );
    await tester.enterText(
      find.byKey(const ValueKey('document-search-metadata-value-0')),
      '1',
    );
    await tester.tap(find.byKey(const ValueKey('document-search-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Annual report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('document hub shows OCR Search for System Admin', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentsScreen(
            user: user,
            apiService: service,
            allowedMenuUrls: const {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('OCR Search'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('document hub shows OCR Search for Department Admin', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'department-admin@example.com',
      name: 'Test Department Admin',
      role: UserRole.departmentAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final service = ApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentsScreen(
            user: user,
            apiService: service,
            allowedMenuUrls: const {'/total-approved'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('OCR Search'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Pending'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('System Admin sees all report cards without role menu URLs', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsScreen(user: user, allowedMenuUrls: const {}),
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reports-group-user-reports')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('reports-group-audit-form')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('reports-group-document-reports')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('reports-group-user-reports')),
      findsOneWidget,
    );
    for (final title in const [
      'Audit Form',
      'Document Report',
      'Upload Reports',
      'Archive Reports',
      'Download Reports',
      'Retrieve Reports',
      'Trash / Untrash Reports',
      'Audit Reports',
      'User Reports',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('All documents'), findsNothing);
  });

  testWidgets(
    'Branch and Department Admins see User Reports without role URLs',
    (WidgetTester tester) async {
      const admins = [
        UserModel(
          email: 'branch-admin@example.com',
          name: 'Test Branch Admin',
          role: UserRole.branchAdmin,
          id: 3,
          token: 'access-token',
          refreshToken: 'refresh-token',
          languageCode: 'en',
        ),
        UserModel(
          email: 'department-admin@example.com',
          name: 'Test Department Admin',
          role: UserRole.departmentAdmin,
          id: 4,
          token: 'access-token',
          refreshToken: 'refresh-token',
          languageCode: 'en',
        ),
      ];

      for (final user in admins) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReportsScreen(user: user, allowedMenuUrls: const {}),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reports-group-user-reports')),
          findsOneWidget,
          reason: '${user.roleLabel} should have access to User Reports.',
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  test('report workbook exports valid Excel data with escaped cell text', () {
    final workbook = ZipDecoder().decodeBytes(
      createReportWorkbook(
        ['Document', 'Title'],
        [
          ['DOC-1', 'A&B <report>'],
        ],
      ),
    );
    final worksheet = workbook.findFile('xl/worksheets/sheet1.xml');

    expect(worksheet, isNotNull);
    final xml = utf8.decode(worksheet!.readBytes()!);
    expect(xml, contains('DOC-1'));
    expect(xml, contains('A&amp;B &lt;report&gt;'));
  });

  testWidgets('report action buttons delegate configured server actions', (
    WidgetTester tester,
  ) async {
    var views = 0;
    var prints = 0;
    var exports = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportActionButtons(
            reports: const [
              {'documentName': 'DOC-UPLOAD'},
            ],
            fileName: 'Audit Reports',
            selectedReport: const {'documentName': 'DOC-UPLOAD'},
            onView: () async {
              views++;
            },
            onPrint: () async {
              prints++;
            },
            onExportExcel: () async {
              exports++;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('report-view-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-print-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-export-excel-button')));
    await tester.pumpAndSettle();

    expect(views, 1);
    expect(prints, 1);
    expect(exports, 1);
  });

  testWidgets('compare page compares selected documents from two files', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    const longFileName =
        'F11_Annual_Report_2026_v9_20260622_123543705_1_final_signed_approved.pdf';
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'branchName': 'Bhubaneswar',
                'departmentName': 'IT',
                'employeeRole': 'BRANCH ADMIN',
                'roleNamesList': ['BRANCH ADMIN'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/api/dashboard/getAllCount/3':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(jsonEncode({'totalDocuments': 2}), 200);
          case '/Dms/CategoryMaster/findActiveCategory':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'categoryName': 'Picture'},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/getAllDocument':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 30, 'fileNo': 'F11', 'fileName': 'Annual Report'},
                  {
                    'id': 31,
                    'fileNo': 'F1102',
                    'fileName': 'Annual Report v21',
                  },
                  {'id': 32, 'fileNo': 'B20', 'fileName': 'Budget Report'},
                ],
              }),
              200,
            );
          case '/Dms/notifications':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/documents/getFile/F11':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 30,
                    'fileNo': 'F11',
                    'fileName': 'Annual Report',
                    'fileList': [
                      {
                        'detailsId': 174,
                        'fileName': longFileName,
                        'categoryId': 1,
                        'version': 'v9',
                        'path':
                            'Main_Branch/IT/2026/Annual_Report/v9/F11_Annual_Report_2026_v9_20260622_123543705_1.pdf',
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/getFile/F1102':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 31,
                    'fileNo': 'F1102',
                    'fileName': 'Annual Report v21',
                    'fileList': [
                      {
                        'detailsId': 177,
                        'fileName':
                            'F11_Annual_Report_2026_v21_20260622_131433477_4.pdf',
                        'categoryId': 1,
                        'version': 'v21',
                        'path':
                            'Main_Branch/IT/2026/Annual_Report/v21/F11_Annual_Report_2026_v21_20260622_131433477_4.pdf',
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/compare':
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'firstFileId': '174',
              'secondFileId': '177',
            });
            return http.Response(
              jsonEncode({
                'response': {
                  'identical': false,
                  'message': 'Files are different',
                  'similarityPercentage': 4.685212298682284,
                  'differences': [],
                },
              }),
              200,
            );
          case '/Dms/api/documents/download/Main_Branch/IT/2026/Annual_Report/v9/F11_Annual_Report_2026_v9_20260622_123543705_1.pdf':
          case '/Dms/api/documents/download/Main_Branch/IT/2026/Annual_Report/v21/F11_Annual_Report_2026_v21_20260622_131433477_4.pdf':
            expect(request.url.queryParameters['action'], 'view');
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
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: CompareDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    final compareAppBar = tester.widget<DmsAppBar>(find.byType(DmsAppBar));
    expect(compareAppBar.toolbarHeight, 72);
    expect(compareAppBar.titleMaxLines, 2);
    final compareHeader = find.byKey(const ValueKey('compare-header'));
    final compareCount = find.byKey(const ValueKey('compare-document-count'));
    expect(compareHeader, findsOneWidget);
    final compareHeaderWidget = tester.widget<Container>(compareHeader);
    expect(
      (compareHeaderWidget.decoration! as BoxDecoration).color,
      AppColors.primary,
    );
    final compareTitle = tester.widget<Text>(find.text('Compare files'));
    expect(compareTitle.style?.color, Colors.white);
    expect(compareTitle.style?.fontSize, 16);
    expect(
      tester
          .widget<Text>(
            find.text(
              'Select one or two files to compare their document content.',
            ),
          )
          .style
          ?.fontSize,
      12,
    );
    expect(compareCount, findsOneWidget);
    expect(tester.getSize(compareHeader).height, inInclusiveRange(160, 180));
    expect(
      find.descendant(of: compareCount, matching: find.text('2')),
      findsOneWidget,
    );
    final modeToggle = tester.widget<SegmentedButton<bool>>(
      find.byType(SegmentedButton<bool>),
    );
    expect(modeToggle.showSelectedIcon, isTrue);
    expect(
      modeToggle.style?.backgroundColor?.resolve({WidgetState.selected}),
      AppColors.accent,
    );
    expect(
      modeToggle.style?.backgroundColor?.resolve(<WidgetState>{}),
      Colors.white,
    );
    expect(
      modeToggle.style?.minimumSize?.resolve(<WidgetState>{}),
      const Size(0, 52),
    );
    expect(
      modeToggle.segments.every((segment) => segment.icon == null),
      isTrue,
    );
    tester.view.physicalSize = const Size(390, 1400);
    await tester.pumpAndSettle();
    expect(tester.getSize(compareHeader).width, lessThanOrEqualTo(358));
    expect(compareCount, findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1200, 1400);
    await tester.pumpAndSettle();

    expect(find.text('Same file'), findsOneWidget);
    expect(find.text('Different files'), findsOneWidget);
    expect(find.text('First File'), findsOneWidget);
    expect(find.text('Second File'), findsOneWidget);
    expect(find.text('Select a file to see documents.'), findsNWidgets(2));
    final firstFileSearch = find.byKey(const ValueKey('first-file-search'));
    await tester.enterText(firstFileSearch, 'f');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('first-file-results')), findsOneWidget);
    expect(find.text('Annual Report'), findsOneWidget);
    expect(find.text('Annual Report v21'), findsOneWidget);
    expect(find.text('Budget Report'), findsNothing);
    await tester.enterText(firstFileSearch, '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('first-file-dropdown-none')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annual Report'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('first-document-174')),
    );
    final fullFileName = find.text(longFileName);
    expect(fullFileName, findsOneWidget);
    expect(
      find.ancestor(
        of: fullFileName,
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('first-document-174')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('second-file-dropdown-none')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annual Report v21'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('second-document-177')),
    );
    await tester.tap(find.byKey(const ValueKey('second-document-177')));
    await tester.pumpAndSettle();
    expect(find.text('Selected: 1/1'), findsNWidgets(2));
    await tester.ensureVisible(find.text('Compare Files'));
    await tester.tap(find.text('Compare Files'));
    await tester.pumpAndSettle();

    expect(find.textContaining('4.7%'), findsOneWidget);
    expect(find.text('File Preview'), findsOneWidget);
    expect(find.text('Visual Diff'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate documents load through the active role API', (
    WidgetTester tester,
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
    var duplicateSearchCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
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
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(jsonEncode({'duplicate': 1}), 200);
          case '/Dms/notifications':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/documents/duplicates':
            expect(request.method, 'GET');
            duplicateSearchCount++;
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
                        'duplicateFilePath':
                            'reports/duplicate-report-copy.pdf',
                      },
                    ],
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
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: DuplicateDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search duplicate file'), findsNothing);
    expect(
      find.byKey(const ValueKey('duplicate-search-field')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('duplicate-search')), findsOneWidget);
    expect(duplicateSearchCount, 1);
    await tester.enterText(
      find.byKey(const ValueKey('duplicate-search-field')),
      'missing',
    );
    await tester.pumpAndSettle();
    expect(find.text('Duplicate report.pdf'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('duplicate-search-field')),
      'copy.pdf',
    );
    await tester.pumpAndSettle();
    expect(find.text('Duplicate report.pdf'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('duplicate-search-field')),
      '43',
    );
    await tester.pumpAndSettle();
    expect(find.text('Duplicate report.pdf'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('duplicate-search')));
    await tester.pumpAndSettle();
    expect(duplicateSearchCount, 2);
    expect(find.text('Duplicate report.pdf'), findsOneWidget);
    expect(find.text('1 duplicate • ID 42'), findsOneWidget);
    await tester.tap(find.text('Duplicate report.pdf'));
    await tester.pumpAndSettle();
    expect(find.text('Compare'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending users can be assigned an active role', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(2200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var pendingLoads = 0;
    var roleWasAssigned = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access-token');
        expect(
          request.url.queryParameters['deviceId'],
          '0b2d662a-fa5e-41dd-a2c7-6482d9fdef63',
        );
        switch (request.url.path) {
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
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 3, 'name': 'Bhubaneswar'},
                  {'id': 4, 'name': 'Cuttack'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'id': 3,
                'branchId': 3,
                'branchName': 'Bhubaneswar',
                'departmentId': 8,
                'departmentName': 'IT',
              }),
              200,
            );
          case '/Dms/employee/pending-by-branch':
            pendingLoads++;
            return http.Response(
              jsonEncode({
                'response': pendingLoads == 1
                    ? [
                        {
                          'id': 63,
                          'employeeId': '2026AGT0020',
                          'name': 'Pending User',
                          'email': 'pending@example.com',
                          'branch': {'id': 3, 'name': 'Bhubaneswar'},
                          'department': {'id': 8, 'name': 'IT'},
                          'mobile': '9879875475',
                          'createdOn': 1780997791013,
                          'createdBy': {'name': 'DEEVAN SINGH'},
                          'role': null,
                        },
                      ]
                    : [],
              }),
              200,
            );
          case '/Dms/RoleMaster/findActiveRole':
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
            roleWasAssigned = true;
            return http.Response(
              jsonEncode({'message': 'Role updated successfully.'}),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: UsersManagementScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending users'), findsOneWidget);
    expect(find.text('Pending User'), findsOneWidget);
    expect(find.text('Bhubaneswar'), findsNWidgets(2));
    final branchPicker = tester.widget<DropdownButtonFormField<String>>(
      find.byType(DropdownButtonFormField<String>),
    );
    expect(branchPicker.initialValue, '3');
    final branchSelector = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byType(DropdownButtonFormField<String>),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(
      branchSelector.items!.map((item) => (item.child as Text).data),
      contains('Cuttack'),
    );
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BRANCH ADMIN'));
    await tester.pumpAndSettle();

    expect(roleWasAssigned, isTrue);
    expect(find.text('No pending users found.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('audit form displays and searches audit log rows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final apiService = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access-token');
        switch (request.url.path) {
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
          case '/Dms/api/dashboard/getAllCount/3':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(jsonEncode({'totalDocument': 12}), 200);
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'name': 'Bhopal'},
                  {'id': 2, 'name': 'Noida'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'id': 3,
                'branchId': 1,
                'branchName': 'Bhopal',
                'departmentId': 1,
                'departmentName': 'IT',
              }),
              200,
            );
          case '/Dms/api/documents/getAllDocumentsAuditLog':
            expect(request.method, 'GET');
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
                {
                  'logId': 2,
                  'employeeId': 4,
                  'employeeName': 'A. Sharma',
                  'formName': 'DocumentsPage',
                  'activity': 'Document review',
                  'branchId': 2,
                  'departmentId': 2,
                  'ipAddress': '127.0.0.2',
                  'status': 'Success',
                  'createdAt': '2025-09-13T10:00:00',
                },
              ]),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AuditFormScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LoginPage'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Employee: DEEWAN SINGH'), findsOneWidget);
    expect(find.text('Employee: A. Sharma'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('audit-search')),
      'DEEWAN',
    );
    await tester.pumpAndSettle();
    expect(find.text('Employee: DEEWAN SINGH'), findsOneWidget);
    expect(find.text('Employee: A. Sharma'), findsNothing);
    expect(
      find.byKey(const ValueKey('audit-mobile-branch-filter')),
      findsOneWidget,
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final mobileBranchFilter = find.byKey(
      const ValueKey('audit-mobile-branch-filter'),
    );
    final branchDropdown = find.descendant(
      of: mobileBranchFilter,
      matching: find.byType(DropdownMenu<String>),
    );
    expect(branchDropdown, findsOneWidget);
    final branchField = tester.widget<DropdownMenu<String>>(branchDropdown);
    expect(branchField.initialSelection, '1');
    expect(
      branchField.dropdownMenuEntries.map((item) => item.label),
      contains('Noida'),
    );
    await tester.tap(branchDropdown);
    await tester.pumpAndSettle();
    expect(find.text('Noida'), findsWidgets);
    await tester.tap(find.text('Noida').last);
    await tester.pumpAndSettle();
    expect(find.text('Employee: DEEWAN SINGH'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('audit-mobile-branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All branches').last);
    await tester.pumpAndSettle();
    expect(find.text('Employee: DEEWAN SINGH'), findsOneWidget);
    await tester.tap(find.byTooltip('Filter audit logs'));
    await tester.pumpAndSettle();
    expect(find.text('Filter audit logs'), findsOneWidget);
    await tester.tap(find.byTooltip('Close filters'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('department admin audit logs are locked to profile scope', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.departmentAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'employeeRole': 'DEPARTMENT ADMIN',
                'roleNamesList': ['DEPARTMENT ADMIN'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(
              jsonEncode({'totalDocumentsByDepartmentId': 1}),
              200,
            );
          case '/Dms/branchmaster/findActiveRole':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                  {'id': 2, 'branchName': 'Other Branch'},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/getAllDocumentsAuditLog':
            return http.Response(
              jsonEncode([
                {
                  'formName': 'IT audit',
                  'employeeName': 'Allowed Employee',
                  'branchId': 1,
                  'branchName': 'Main Branch',
                  'departmentId': 8,
                  'departmentName': 'IT',
                  'status': 'Success',
                },
                {
                  'formName': 'Finance audit',
                  'employeeName': 'Other Department',
                  'branchId': 1,
                  'branchName': 'Main Branch',
                  'departmentId': 9,
                  'departmentName': 'Finance',
                  'status': 'Success',
                },
                {
                  'formName': 'Other branch audit',
                  'employeeName': 'Other Branch Employee',
                  'branchId': 2,
                  'branchName': 'Other Branch',
                  'departmentId': 8,
                  'departmentName': 'IT',
                  'status': 'Success',
                },
              ]),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'branch': {'id': 1, 'name': 'Main Branch'},
                'department': {'id': 8, 'name': 'IT'},
              }),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AuditFormScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('IT audit'), findsOneWidget);
    expect(find.text('Finance audit'), findsNothing);
    expect(find.text('Other branch audit'), findsNothing);
    final lockedBranchField = tester.widget<DropdownMenu<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('audit-mobile-branch-filter')),
        matching: find.byType(DropdownMenu<String>),
      ),
    );
    expect(lockedBranchField.initialSelection, '1');
    expect(lockedBranchField.enabled, isFalse);
    await tester.tap(find.byTooltip('Filter audit logs'));
    await tester.pumpAndSettle();
    final lockedDepartmentField = tester.widget<DropdownMenu<String>>(
      find.byKey(const ValueKey('audit-mobile-department-8')),
    );
    expect(lockedDepartmentField.initialSelection, '8');
    expect(lockedDepartmentField.enabled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('user reports load employee profile and branch filters', (
    WidgetTester tester,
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
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            expect(request.method, 'GET');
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
          case '/Dms/branchmaster/findAll':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'id': 3,
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'name': 'Main Branch'},
                'department': {'name': 'IT'},
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'departmentName': 'IT'},
                ],
              }),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: UserReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Employee details'), findsOneWidget);
    expect(find.text('Test User'), findsOneWidget);
    expect(find.text('person@example.com'), findsOneWidget);
    final branchFilter = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('user-report-branch')),
    );
    expect(branchFilter.initialValue, '1');
    expect(branchFilter.onChanged, isNull);
    expect(branchFilter.decoration.enabled, isFalse);
    expect(branchFilter.decoration.fillColor, const Color(0xFFE5E7EB));
    final departmentFilter = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('user-report-department-1')),
    );
    expect(departmentFilter.onChanged, isNotNull);
    expect(find.text('Department'), findsOneWidget);
    final statusFilter = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('user-report-status')),
    );
    expect(statusFilter.initialValue, '');
    expect(statusFilter.onChanged, isNotNull);
    await tester.tap(find.byKey(const ValueKey('user-report-status')));
    await tester.pumpAndSettle();
    expect(find.text('All'), findsWidgets);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Inactive'), findsOneWidget);
    await tester.tap(find.text('Active').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('user-report-status')),
          )
          .initialValue,
      'Active',
    );
    await tester.tap(find.byKey(const ValueKey('user-report-department-1')));
    await tester.pumpAndSettle();
    expect(find.text('IT'), findsWidgets);
    await tester.tap(find.text('IT').last);
    await tester.pumpAndSettle();
    expect(find.text('IT'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upload report loads its role, account context, and filters', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var reportSearchCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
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
          case '/Dms/api/dashboard/getAllCount/3':
            expect(request.method, 'GET');
            return http.Response(jsonEncode({'totalDocuments': 2}), 200);
          case '/Dms/employee/findById/3':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'id': 2, 'name': 'Noida'},
                'department': {'name': 'IT'},
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 2, 'branchName': 'Noida'},
                  {'id': 1, 'branchName': 'Bhopal'},
                ],
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/2':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 6, 'departmentName': 'IT', 'branchId': 2},
                ],
              }),
              200,
            );
          case '/Dms/CategoryMaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 4, 'categoryName': 'Budget Allocation Report'},
                ],
              }),
              200,
            );
          case '/Dms/jasper-report/search':
            expect(request.method, 'POST');
            expect(
              jsonDecode(request.body),
              reportSearchCount == 0
                  ? {
                      'branchId': 2,
                      'departmentId': null,
                      'categoryId': null,
                      'empId': '3',
                      'fromDate': null,
                      'toDate': null,
                      'actionTypes': ['UPLOAD', 'APPROVE', 'REJECT'],
                    }
                  : {
                      'branchId': 2,
                      'departmentId': '6',
                      'categoryId': null,
                      'empId': '3',
                      'fromDate': null,
                      'toDate': null,
                      'actionTypes': ['REJECT'],
                    },
            );
            reportSearchCount++;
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
                  'title': 'Title three',
                  'subject': 'Subject three',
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
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: UploadReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Uploaded Document'), findsOneWidget);
    expect(find.text('Branch'), findsOneWidget);
    expect(find.text('Department'), findsOneWidget);
    final branchFilter = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('report-branch-filter')),
    );
    expect(branchFilter.initialValue, '2');
    expect(branchFilter.onChanged, isNull);
    final departmentFilter = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('report-department-filter')),
    );
    expect(departmentFilter.onChanged, isNotNull);
    expect(
      find.byKey(const ValueKey('report-category-filter')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('report-action-type-filter')),
      findsOneWidget,
    );
    expect(find.text('DOC001'), findsOneWidget);
    expect(find.text('Budget Allocation Report'), findsOneWidget);
    expect(find.text('02/02/2026'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report-action-type-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Upload'), findsOneWidget);
    expect(find.text('Approve'), findsAtLeastNWidgets(2));
    expect(find.text('Rejected'), findsOneWidget);
    await tester.tap(find.text('Rejected'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-department-filter')));
    await tester.pumpAndSettle();
    expect(find.text('IT'), findsOneWidget);
    expect(find.text('MACRO'), findsNothing);
    await tester.tap(find.text('IT').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(1000, 30));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('DOC001'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
    expect(find.text('Action by'), findsOneWidget);
    expect(find.text('admin@example.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('user upload has optional editable metadata rows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'employeeRole': 'USER',
                'roleNamesList': ['USER'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/CategoryMaster/findActiveCategory':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 11, 'name': 'Images'},
                ],
              }),
              200,
            );
          case '/Dms/YearMaster/findActiveYear':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 2026, 'year': '2026'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'id': 3,
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'id': 1, 'name': 'Main Branch'},
                'department': {'id': 1, 'name': 'IT'},
              }),
              200,
            );
          case '/Dms/api/documents/pending/employee/3':
          case '/Dms/notifications':
            return http.Response(jsonEncode({'response': []}), 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: UploadDocumentsScreen(user: user, apiService: service),
      ),
    );
    await tester.pumpAndSettle();

    final categoryDropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('upload-category-dropdown')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(categoryDropdown.isExpanded, isTrue);
    expect(categoryDropdown.menuMaxHeight, 320);
    expect(find.text('Select a category'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('upload-category-dropdown')));
    await tester.pumpAndSettle();
    expect(find.text('Images'), findsWidgets);
    await tester.tap(find.text('Images').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('upload-category-dropdown')),
          )
          .initialValue,
      '11',
    );
    final yearDropdown = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('upload-year-dropdown')),
    );
    expect(yearDropdown.initialValue, '2026');

    expect(find.text('Metadata (Optional)'), findsOneWidget);
    expect(find.byKey(const ValueKey('upload-metadata-key-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('upload-metadata-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('upload-metadata-key-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('upload-metadata-remove-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('upload-metadata-key-1')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Branch Admin upload uses the employee branch when editing a document',
    (WidgetTester tester) async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Branch Admin',
        role: UserRole.branchAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final apiService = ApiService(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/Dms/api/EmpRole/3/roles/active':
              return http.Response(
                jsonEncode({
                  'employeeId': 3,
                  'employeeName': 'Branch Admin',
                  'employeeRole': 'BRANCH ADMIN',
                  'roleNamesList': ['BRANCH ADMIN'],
                  'email': 'person@example.com',
                }),
                200,
              );
            case '/Dms/CategoryMaster/findActiveCategory':
            case '/Dms/YearMaster/findActiveYear':
            case '/Dms/api/documents/pendingByBranch/1/1':
            case '/Dms/notifications':
              return http.Response(jsonEncode({'response': []}), 200);
            case '/Dms/employee/findById/3':
              return http.Response(
                jsonEncode({
                  'name': 'Branch Admin',
                  'email': 'person@example.com',
                  'branch': {'id': 1, 'name': 'Employee Branch'},
                  'department': {'name': 'IT'},
                }),
                200,
              );
            case '/Dms/api/dashboard/getAllCount/3':
              return http.Response(jsonEncode({'totalDocument': 0}), 200);
            case '/Dms/api/documents/findBy/123':
              return http.Response(
                jsonEncode({
                  'response': {
                    'id': 123,
                    'branchMaster': {'id': 2, 'name': 'Different Branch'},
                    'departmentMaster': {'name': 'HR'},
                    'documentDetails': <Map<String, dynamic>>[],
                  },
                }),
                200,
              );
            default:
              fail('Unexpected API request: ${request.url}');
          }
        }),
      );
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: UploadDocumentsScreen(
            user: user,
            apiService: apiService,
            documentHeaderId: '123',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Employee Branch'), findsOneWidget);
      expect(find.text('Different Branch'), findsNothing);
      final branchField = tester.widget<InputDecorator>(
        find.ancestor(
          of: find.text('Employee Branch'),
          matching: find.byType(InputDecorator),
        ),
      );
      expect(branchField.decoration.enabled, isFalse);
      expect(branchField.decoration.fillColor, const Color(0xFFE5E7EB));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('User uploaded reports lock branch and department to profile', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'employeeRole': 'USER',
                'roleNamesList': ['USER'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                  {'id': 2, 'branchName': 'Other Branch'},
                ],
              }),
              200,
            );
          case '/Dms/CategoryMaster/findAll':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(jsonEncode({'totalDocuments': 0}), 200);
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'id': 1, 'name': 'Main Branch'},
                'department': {'id': 11, 'name': 'IT'},
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(
              jsonEncode([
                {'id': 11, 'departmentName': 'IT', 'branchId': 1},
              ]),
              200,
            );
          case '/Dms/jasper-report/search':
            expect(jsonDecode(request.body), {
              'branchId': 1,
              'departmentId': '11',
              'categoryId': null,
              'empId': '3',
              'fromDate': null,
              'toDate': null,
              'actionTypes': ['UPLOAD', 'APPROVE', 'REJECT'],
            });
            return http.Response(jsonEncode([]), 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: UploadReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    final branchFilter = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('report-branch-filter')),
    );
    expect(branchFilter.initialValue, '1');
    expect(branchFilter.onChanged, isNull);
    expect(branchFilter.decoration.enabled, isFalse);
    expect(branchFilter.decoration.fillColor, const Color(0xFFE5E7EB));
    final departmentFilter = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const ValueKey('report-department-filter')),
    );
    expect(departmentFilter.initialValue, '11');
    expect(departmentFilter.onChanged, isNull);
    expect(departmentFilter.decoration.enabled, isFalse);
    expect(departmentFilter.decoration.fillColor, const Color(0xFFE5E7EB));
    expect(tester.takeException(), isNull);
  });

  testWidgets('system admin archive and download search all matching records', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final requestBodies = <Map<String, dynamic>>[];
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test Admin',
                'employeeRole': 'SYSTEM ADMIN',
                'roleNamesList': ['SYSTEM ADMIN'],
                'email': 'admin@example.com',
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
          case '/Dms/CategoryMaster/findAll':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/jasper-report/search':
            expect(request.method, 'POST');
            requestBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            return http.Response(jsonEncode([]), 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: ArchiveReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      MaterialApp(
        home: DownloadReportsScreen(
          user: user,
          apiService: apiService,
          searchOnLoad: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(requestBodies, [
      {
        'branchId': null,
        'departmentId': null,
        'categoryId': null,
        'empId': null,
        'fromDate': null,
        'toDate': null,
        'actionTypes': ['ARCHIVE'],
      },
      {
        'branchId': null,
        'departmentId': null,
        'categoryId': null,
        'empId': null,
        'fromDate': null,
        'toDate': null,
        'actionTypes': ['DOWNLOAD'],
      },
    ]);
  });

  testWidgets('download reports search uses branch-specific filters', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    final today = DateTime.now();
    final expectedStartDate = DateTime(
      today.year,
      today.month,
      today.day,
    ).toUtc().toIso8601String();
    final expectedEndDate = DateTime(
      today.year,
      today.month,
      today.day,
      23,
      59,
      59,
      999,
    ).toUtc().toIso8601String();
    var searchCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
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
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'branch': {'id': 1, 'name': 'Main Branch'},
                'department': {'name': 'IT'},
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'departmentName': 'IT'},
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
          case '/Dms/jasper-report/search':
            expect(request.method, 'POST');
            expect(
              jsonDecode(request.body),
              searchCount == 0
                  ? {
                      'branchId': 1,
                      'departmentId': null,
                      'categoryId': null,
                      'empId': '3',
                      'fromDate': null,
                      'toDate': null,
                      'actionTypes': ['DOWNLOAD'],
                    }
                  : {
                      'branchId': 1,
                      'departmentId': '1',
                      'categoryId': null,
                      'empId': '3',
                      'fromDate': expectedStartDate,
                      'toDate': expectedEndDate,
                      'actionTypes': ['DOWNLOAD'],
                    },
            );
            searchCount++;
            return http.Response(
              jsonEncode([
                {
                  'documentName': 'DOC001',
                  'title': 'Annual report',
                  'category': 'Finance',
                  'actionType': 'DOWNLOAD',
                  'version': '1.0',
                },
              ]),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: DownloadReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Download Reports'), findsOneWidget);
    expect(find.text('DOC001'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report-branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Branch').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-department-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IT'));
    await tester.pumpAndSettle();
    for (final label in ['From Date', 'To Date']) {
      final dateField = find.widgetWithText(TextFormField, label);
      await tester.tap(dateField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(searchCount, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retrieve report search posts RETRIEVE only when searched', (
    WidgetTester tester,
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
    var searchCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'branchName': 'Main Branch',
                'employeeRole': 'BRANCH ADMIN',
                'roleNamesList': ['BRANCH ADMIN'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'branch': {'id': 1, 'name': 'Main Branch'},
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/CategoryMaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 4, 'categoryName': 'Finance'},
                ],
              }),
              200,
            );
          case '/Dms/jasper-report/search':
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'branchId': 1,
              'departmentId': null,
              'categoryId': null,
              'empId': '3',
              'fromDate': null,
              'toDate': null,
              'actionTypes': ['RETRIEVE'],
            });
            searchCount++;
            return http.Response(
              jsonEncode([
                {
                  'documentName': 'DOC-RETRIEVE',
                  'title': 'Retrieved report',
                  'actionType': 'RETRIEVE',
                },
              ]),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: RetryReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retrieve Reports'), findsOneWidget);
    expect(searchCount, 0);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(searchCount, 1);
    expect(find.text('DOC-RETRIEVE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trash report search posts TRASH and UNTRASH when searched', (
    WidgetTester tester,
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
    var searchCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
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
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'branch': {'id': 1, 'name': 'Main Branch'},
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/CategoryMaster/findAll':
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/jasper-report/search':
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'branchId': 1,
              'departmentId': null,
              'categoryId': null,
              'empId': '3',
              'fromDate': null,
              'toDate': null,
              'actionTypes': ['TRASH', 'UNTRASH'],
            });
            searchCount++;
            return http.Response(
              jsonEncode([
                {
                  'documentName': 'DOC-TRASH',
                  'title': 'Trashed report',
                  'category': 'Finance',
                  'actionDate': '2026-11-19',
                  'actionBy': 'Test User',
                },
              ]),
              200,
            );
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: TrashReportsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Trash / Untrash Reports'), findsOneWidget);
    expect(find.text('Trash Reports'), findsOneWidget);
    expect(find.text('Branch'), findsOneWidget);
    expect(find.text('Department'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Action Type'), findsOneWidget);
    expect(find.text('From Date'), findsOneWidget);
    expect(find.text('To Date'), findsOneWidget);
    expect(searchCount, 0);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(searchCount, 1);
    expect(find.text('DOC-TRASH'), findsOneWidget);
    expect(find.text('Export Excel'), findsOneWidget);
    expect(find.byType(DataTable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trash documents load and open QR and attached file', (
    WidgetTester tester,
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
    var trashSearchCount = 0;
    var restoreRequested = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'branchName': 'Noida',
                'departmentName': 'IT',
                'employeeRole': 'BRANCH ADMIN',
                'roleNamesList': ['BRANCH ADMIN'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/notifications':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(jsonEncode({'response': []}), 200);
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(jsonEncode({'totalDocuments': 0}), 200);
          case '/Dms/api/documents/approvedTrashByEmp':
            expect(request.headers['employeeid'], '3');
            trashSearchCount++;
            if (restoreRequested) {
              return http.Response(jsonEncode({'response': []}), 200);
            }
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 40,
                    'fileNo': 'T-40',
                    'title': 'Trashed receipt',
                    'departmentName': 'IT',
                    'documentDetails': [
                      {
                        'docName': 'AGT_Receipt_2024_L2.06.png',
                        'path':
                            'Noida/IT/2024/Receipt/L2.06/AGT_Receipt_2024_L2.06_20260113_162917591_3.png',
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/delete-status/40':
            expect(request.method, 'PUT');
            expect(request.url.queryParameters['isDeleted'], 'false');
            expect(
              request.url.queryParameters['deviceId'],
              AppConstants.deviceId,
            );
            restoreRequested = true;
            return http.Response(jsonEncode({'status': 200}), 200);
          case '/Dms/api/documents/documents/download/qr/40':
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
          case '/Dms/api/documents/download/Noida/IT/2024/Receipt/L2.06/AGT_Receipt_2024_L2.06_20260113_162917591_3.png':
            expect(request.url.queryParameters['action'], 'view');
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
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: TrashDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('document-search-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('trash-restore-40')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('document-filter-search')),
      findsOneWidget,
    );
    expect(trashSearchCount, 1);
    await tester.enterText(
      find.byKey(const ValueKey('document-search-field')),
      'AGT_Receipt',
    );
    expect(find.text('Trashed receipt'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('document-search-field')),
      '',
    );
    await tester.tap(find.byKey(const ValueKey('document-filter-search')));
    await tester.pumpAndSettle();
    expect(trashSearchCount, 2);
    expect(find.text('Trashed receipt'), findsOneWidget);
    await tester.tap(find.text('Trashed receipt'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('QR Code'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('QR Code'), findsOneWidget);
    await tester.tap(find.text('QR Code'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Attached Files'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.scrollUntilVisible(
      find.text('AGT_Receipt_2024_L2.06.png'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('AGT_Receipt_2024_L2.06.png'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('trash-detail-restore')),
    );
    await tester.tap(find.byKey(const ValueKey('trash-detail-restore')));
    await tester.pumpAndSettle();
    expect(find.text('Restore document?'), findsOneWidget);
    expect(
      find.text(
        'Restore "Trashed receipt" from trash? '
        'It will be removed from the Trash list.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(restoreRequested, isFalse);
    expect(find.text('Trashed receipt'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('trash-restore-40')));
    await tester.tap(find.byKey(const ValueKey('trash-restore-40')));
    await tester.pumpAndSettle();
    expect(find.text('Restore document?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-trash-row-restore')));
    await tester.pumpAndSettle();
    expect(restoreRequested, isTrue);
    expect(trashSearchCount, 3);
    expect(find.text('Trashed receipt'), findsNothing);
    expect(find.text('Document restored from trash.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('rejected documents load and show rejected details and QR', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var detailRequested = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/EmpRole/3/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': 3,
                'employeeName': 'Test User',
                'branchName': 'Main Branch',
                'departmentName': 'IT',
                'employeeRole': 'USER',
                'roleNamesList': ['USER'],
                'email': 'person@example.com',
              }),
              200,
            );
          case '/Dms/api/dashboard/getAllCount/3':
            return http.Response(
              jsonEncode({
                'response': {'rejected': 1},
              }),
              200,
            );
          case '/Dms/branchmaster/findActiveRole':
            return http.Response(
              jsonEncode({
                'response': [
                  {'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'name': 'Main Branch'},
                'department': {'name': 'IT'},
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'departmentName': 'IT'},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/rejected/employee/3':
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 153,
                    'fileNo': 'R-153',
                    'title': 'Rejected file',
                    'departmentName': 'IT',
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/byDocumentHeader/153/REJECTED':
            detailRequested = true;
            return http.Response(
              jsonEncode({
                'id': 153,
                'title': 'Rejected file',
                'fileNo': 'R-153',
                'branchName': 'Main Branch',
                'departmentName': 'IT',
                'subject': 'Budget',
                'categoryName': 'Finance',
              }),
              200,
            );
          case '/Dms/api/documents/documents/download/qr/153':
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
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: RejectedDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('branch-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('department-filter')), findsOneWidget);
    final branchFilter = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('branch-filter')),
    );
    expect(branchFilter.initialValue, 'Main Branch');
    expect(branchFilter.onChanged, isNull);
    final departmentFilter = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('department-filter')),
    );
    expect(departmentFilter.initialValue, 'IT');
    expect(departmentFilter.onChanged, isNull);
    expect(
      find.byKey(const ValueKey('document-filter-search')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('document-search-field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('document-search-field')),
      'missing',
    );
    await tester.pumpAndSettle();
    expect(find.text('Rejected file'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('document-search-field')),
      '',
    );
    await tester.pumpAndSettle();
    expect(find.text('Rejected file'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('document-filter-search')));
    await tester.pumpAndSettle();
    expect(find.text('Rejected file'), findsOneWidget);
    expect(find.text('IT'), findsWidgets);
    await tester.tap(find.text('Rejected file'));
    await tester.pumpAndSettle();

    expect(detailRequested, isTrue);
    final detailAppBar = tester.widget<DmsAppBar>(find.byType(DmsAppBar));
    expect(detailAppBar.titleMaxLines, 2);
    expect(detailAppBar.toolbarHeight, 72);
    expect(find.text('Main Branch'), findsOneWidget);
    expect(find.text('Budget'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('QR Code'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('QR Code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR Code'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'System Admin rejected departments stay disabled until a branch is chosen',
    (WidgetTester tester) async {
      const user = UserModel(
        email: 'admin@example.com',
        name: 'Test Admin',
        role: UserRole.systemAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final requestedPaths = <String>[];
      final apiService = ApiService(
        client: MockClient((request) async {
          requestedPaths.add(request.url.path);
          switch (request.url.path) {
            case '/Dms/api/EmpRole/3/roles/active':
              return http.Response(
                jsonEncode({
                  'employeeId': 3,
                  'employeeName': 'Test Admin',
                  'employeeRole': 'SYSTEM_ADMIN',
                  'roleNamesList': ['SYSTEM_ADMIN'],
                  'email': 'admin@example.com',
                }),
                200,
              );
            case '/Dms/branchmaster/findAll':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'branchMasterId': 1, 'branchMasterName': 'Main Branch'},
                    {'branchMasterId': 2, 'branchMasterName': 'Other Branch'},
                  ],
                }),
                200,
              );
            case '/Dms/DepartmentMaster/findByBranch/1':
              return http.Response(
                jsonEncode([
                  {
                    'departmentMasterId': 11,
                    'departmentMasterName': 'IT',
                    'branchMasterId': 1,
                  },
                  {
                    'departmentMasterId': 12,
                    'departmentMasterName': 'HR',
                    'branchMasterId': 1,
                  },
                  {
                    'departmentMasterId': 21,
                    'departmentMasterName': 'Finance',
                    'branchMasterId': 2,
                  },
                ]),
                200,
              );
            case '/Dms/DepartmentMaster/findByBranch/2':
              return http.Response(
                jsonEncode([
                  {
                    'departmentMasterId': 21,
                    'departmentMasterName': 'Finance',
                    'branchMasterId': 2,
                  },
                ]),
                200,
              );
            case '/Dms/api/documents/rejectedByEmp':
              expect(request.headers['employeeid'], '3');
              return http.Response(
                jsonEncode({
                  'response': [
                    {
                      'id': 301,
                      'title': 'Rejected IT file',
                      'branchName': 'Main Branch',
                      'departmentName': 'IT',
                    },
                    {
                      'id': 302,
                      'title': 'Rejected Finance file',
                      'branchName': 'Other Branch',
                      'departmentName': 'Finance',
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
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: RejectedDocumentsScreen(user: user, apiService: apiService),
        ),
      );
      await tester.pumpAndSettle();

      expect(requestedPaths, isNot(contains('/Dms/DepartmentMaster/findAll')));
      final departmentFilter = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('department-filter')),
      );
      expect(departmentFilter.onChanged, isNull);
      expect(departmentFilter.decoration.enabled, isFalse);
      expect(departmentFilter.decoration.fillColor, const Color(0xFFE5E7EB));

      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Branch').last);
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/Dms/DepartmentMaster/findByBranch/1'));
      final selectedBranchDepartmentFilter = tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('department-filter')),
          );
      expect(selectedBranchDepartmentFilter.onChanged, isNotNull);
      expect(selectedBranchDepartmentFilter.decoration.enabled, isTrue);

      await tester.tap(find.byKey(const ValueKey('department-filter')));
      await tester.pumpAndSettle();
      expect(find.text('IT'), findsOneWidget);
      expect(find.text('HR'), findsOneWidget);
      expect(find.text('Finance'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Branch Admin rejected departments disable when no branch is selected',
    (WidgetTester tester) async {
      const user = UserModel(
        email: 'admin@example.com',
        name: 'Branch Admin',
        role: UserRole.branchAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final requestedPaths = <String>[];
      final apiService = ApiService(
        client: MockClient((request) async {
          requestedPaths.add(request.url.path);
          switch (request.url.path) {
            case '/Dms/api/EmpRole/3/roles/active':
              return http.Response(
                jsonEncode({
                  'employeeId': 3,
                  'employeeName': 'Branch Admin',
                  'employeeRole': 'BRANCH_ADMIN',
                  'roleNamesList': ['BRANCH_ADMIN'],
                  'email': 'admin@example.com',
                }),
                200,
              );
            case '/Dms/branchmaster/findAll':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'id': 1, 'branchName': 'Main Branch'},
                    {'id': 2, 'branchName': 'Other Branch'},
                  ],
                }),
                200,
              );
            case '/Dms/employee/findById/3':
              return http.Response(
                jsonEncode({
                  'name': 'Branch Admin',
                  'email': 'admin@example.com',
                  'branch': {'id': 1, 'name': 'Main Branch'},
                }),
                200,
              );
            case '/Dms/DepartmentMaster/findByBranch/1':
              return http.Response(
                jsonEncode([
                  {'id': 11, 'name': 'IT', 'branchMasterId': 1},
                  {'id': 12, 'name': 'HR', 'branchMasterId': 1},
                  {'id': 21, 'name': 'Finance', 'branchMasterId': 2},
                ]),
                200,
              );
            case '/Dms/api/documents/rejectedByEmp':
              return http.Response(jsonEncode({'response': []}), 200);
            default:
              fail('Unexpected API request: ${request.url}');
          }
        }),
      );
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: RejectedDocumentsScreen(user: user, apiService: apiService),
        ),
      );
      await tester.pumpAndSettle();

      final branchFilter = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('branch-filter')),
      );
      expect(branchFilter.initialValue, '*');
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const ValueKey('department-filter')),
            )
            .onChanged,
        isNull,
      );
      expect(requestedPaths, contains('/Dms/DepartmentMaster/findByBranch/1'));

      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Branch').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const ValueKey('department-filter')),
            )
            .onChanged,
        isNotNull,
      );

      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All branches').last);
      await tester.pumpAndSettle();
      final unselectedDepartmentFilter = tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('department-filter')),
          );
      expect(unselectedDepartmentFilter.onChanged, isNull);
      expect(unselectedDepartmentFilter.decoration.enabled, isFalse);
      expect(
        unselectedDepartmentFilter.decoration.fillColor,
        const Color(0xFFE5E7EB),
      );

      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Branch').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const ValueKey('department-filter')),
            )
            .onChanged,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Department Admin rejected departments are selectable within employee branch',
    (WidgetTester tester) async {
      const user = UserModel(
        email: 'admin@example.com',
        name: 'Department Admin',
        role: UserRole.departmentAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final apiService = ApiService(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/Dms/api/EmpRole/3/roles/active':
              return http.Response(
                jsonEncode({
                  'employeeId': 3,
                  'employeeName': 'Department Admin',
                  'employeeRole': 'DEPARTMENT ADMIN',
                  'roleNamesList': ['DEPARTMENT ADMIN'],
                  'email': 'admin@example.com',
                }),
                200,
              );
            case '/Dms/branchmaster/findAll':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'id': 1, 'branchName': 'Main Branch'},
                    {'id': 2, 'branchName': 'Other Branch'},
                  ],
                }),
                200,
              );
            case '/Dms/employee/findById/3':
              return http.Response(
                jsonEncode({
                  'name': 'Department Admin',
                  'email': 'admin@example.com',
                  'branch': {'id': 1, 'name': 'Main Branch'},
                  'department': {'id': 11, 'name': 'IT'},
                }),
                200,
              );
            case '/Dms/DepartmentMaster/findByBranch/1':
              return http.Response(
                jsonEncode([
                  {'id': 11, 'departmentName': 'IT', 'branchId': 1},
                  {'id': 12, 'departmentName': 'Finance', 'branchId': 1},
                ]),
                200,
              );
            case '/Dms/api/documents/rejectedByEmp':
              return http.Response(
                jsonEncode({
                  'response': [
                    {
                      'id': 301,
                      'title': 'IT rejected file',
                      'branchName': 'Main Branch',
                      'departmentName': 'IT',
                    },
                    {
                      'id': 302,
                      'title': 'Finance rejected file',
                      'branchName': 'Main Branch',
                      'departmentName': 'Finance',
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
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: RejectedDocumentsScreen(user: user, apiService: apiService),
        ),
      );
      await tester.pumpAndSettle();

      final branchFilter = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('branch-filter')),
      );
      expect(branchFilter.initialValue, '*');
      expect(branchFilter.onChanged, isNotNull);
      final initialDepartmentFilter = tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('department-filter')),
          );
      expect(initialDepartmentFilter.initialValue, '*');
      expect(initialDepartmentFilter.onChanged, isNull);
      expect(initialDepartmentFilter.decoration.enabled, isFalse);
      expect(
        initialDepartmentFilter.decoration.fillColor,
        const Color(0xFFE5E7EB),
      );
      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Branch').last);
      await tester.pumpAndSettle();
      final departmentFilter = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('department-filter')),
      );
      expect(departmentFilter.onChanged, isNotNull);
      await tester.tap(find.byKey(const ValueKey('department-filter')));
      await tester.pumpAndSettle();
      expect(find.text('IT'), findsOneWidget);
      expect(find.text('Finance'), findsOneWidget);
      await tester.tap(find.text('Finance').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('document-filter-search')));
      await tester.pumpAndSettle();
      expect(find.text('IT rejected file'), findsNothing);
      expect(find.text('Finance rejected file'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('approved screen loads documents and displays share results', (
    WidgetTester tester,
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
    var shareListRequests = 0;
    var shareCreateRequests = 0;
    var trashStatusUpdated = false;
    var failNextShareRequest = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/documents/approvedByEmp':
            if (trashStatusUpdated) {
              return http.Response(jsonEncode({'response': []}), 200);
            }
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
                    'documentDetails': [
                      {'id': 201},
                      {'id': 202},
                    ],
                    'uploadedDocumentList': [
                      {
                        'id': 999,
                        'originalName': 'report.png',
                        'path': 'Main_Branch/IT/2021/report.png',
                      },
                    ],
                    'noOfAttachedFiles': 2,
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/byDocumentHeader/152/ALL':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'documentHeaderId': 152,
                'documentDetails': [
                  {'documentDetailId': 201},
                  {'documentDetailId': 202},
                ],
              }),
              200,
            );
          case '/Dms/api/documents/delete-status/201':
          case '/Dms/api/documents/delete-status/202':
            expect(request.method, 'PUT');
            expect(request.url.queryParameters['isDeleted'], 'true');
            trashStatusUpdated = true;
            return http.Response(jsonEncode({'status': 200}), 200);
          case '/Dms/employee/current/branch-department':
            expect(request.method, 'GET');
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 3, 'name': 'Test User', 'active': true},
                  {
                    'id': 45,
                    'name': 'Alicia',
                    'email': 'alicia@example.com',
                    'active': true,
                  },
                  {'id': 46, 'name': 'Inactive', 'active': false},
                ],
              }),
              200,
            );
          case '/Dms/document-share/document/152/shares':
            expect(request.method, 'GET');
            shareListRequests++;
            return http.Response(
              jsonEncode({
                'response': shareListRequests == 1
                    ? [
                        {'email': 'recipient@example.com', 'status': 'SHARED'},
                      ]
                    : [
                        {'name': 'Alicia', 'status': 'SHARED'},
                      ],
              }),
              200,
            );
          case '/Dms/document-share/share':
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'documentHeaderId': 152,
              'documentDetailIds': [201, 202],
              'recipientIds': [45],
              'endTime': null,
            });
            shareCreateRequests++;
            if (failNextShareRequest) {
              return http.Response(
                jsonEncode({
                  'response': {'status': 'Created 0 total shares'},
                }),
                400,
              );
            }
            return http.Response(jsonEncode({'status': 200}), 200);
          case '/Dms/notifications':
            expect(request.url.queryParameters['employeeId'], '3');
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 90,
                    'title': 'Approved document notification',
                    'message': 'A document was approved.',
                    'read': false,
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/documents/download/qr/152':
            return http.Response('QR generation failed', 500);
          case '/Dms/api/documents/download/Main_Branch/IT/2021/report.png':
            expect(request.url.queryParameters['action'], 'view');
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
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: ApprovedDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Approved file'), findsOneWidget);
    expect(find.text('SN: '), findsOneWidget);
    expect(find.text('Subject: '), findsOneWidget);
    expect(find.text('Category: '), findsOneWidget);
    expect(find.text('Attachments: '), findsOneWidget);
    expect(find.text('File No. dfsf'), findsOneWidget);
    expect(find.text('Quarterly update'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Approved document notification'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.delete_outline),
          )
          .onPressed,
      isNotNull,
    );
    await tester.ensureVisible(find.byTooltip('Move to trash'));
    await tester.tap(find.byTooltip('Move to trash'));
    await tester.pumpAndSettle();
    expect(find.text('Move document to trash?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Share'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Shares for Approved file'), findsOneWidget);
    expect(find.textContaining('recipient@example.com'), findsOneWidget);
    expect(find.text('Alicia'), findsOneWidget);
    expect(find.text('Inactive'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('share-recipient-45')));
    await tester.tap(find.text('Share document'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Share document?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shareCreateRequests, 0);
    await tester.tap(find.text('Share document'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shareCreateRequests, 1);
    expect(shareListRequests, 2);
    expect(find.text('Share result'), findsOneWidget);
    expect(find.text('Document shared successfully'), findsOneWidget);
    expect(
      find.text('The selected recipients can now access this document.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    failNextShareRequest = true;
    await tester.tap(find.text('Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('share-recipient-45')));
    await tester.tap(find.text('Share document'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shareCreateRequests, 2);
    expect(find.text('Share result'), findsOneWidget);
    expect(find.text('Unable to share document'), findsOneWidget);
    expect(find.textContaining('Created 0 total shares'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.scrollUntilVisible(
      find.text('QR Code'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('QR Code'));
    await tester.pumpAndSettle();
    expect(find.text('QR Code'), findsOneWidget);
    expect(find.text('Retry QR code'), findsOneWidget);
    expect(find.text('File No.'), findsOneWidget);
    expect(find.text('dfsf'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pump();
    expect(find.text('Shares'), findsOneWidget);
    expect(find.text('report.png'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('approved-detail-share')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('approved-detail-trash')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('approved-detail-share')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Shares for Approved file'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('approved-detail-trash')));
    await tester.pumpAndSettle();
    expect(find.text('Move document to trash?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('report.png'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('report.png'), findsWidgets);
    expect(find.text('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('approved-detail-trash')),
    );
    await tester.tap(find.byKey(const ValueKey('approved-detail-trash')));
    await tester.pumpAndSettle();
    expect(find.text('Move document to trash?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Move to trash'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(trashStatusUpdated, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Document moved to trash.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('Approved list Move to trash uses backend attachment ID', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var statusUpdated = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/api/documents/approvedByEmp':
            expect(request.method, 'GET');
            expect(request.headers['employeeid'], '3');
            if (statusUpdated) {
              return http.Response(jsonEncode({'response': []}), 200);
            }
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'id': 999,
                    'documentHeaderId': 100,
                    'fileNo': 'FILE-213',
                    'title': 'Approved for trash',
                    'documentDetails': <Map<String, dynamic>>[],
                    'uploadedDocumentList': [
                      {
                        'id': 213,
                        'docName': 'report.pdf',
                        'path': 'Main_Branch/IT/2026/report.pdf',
                        'status': 'APPROVED',
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/delete-status/213':
            expect(request.method, 'PUT');
            expect(request.url.queryParameters['isDeleted'], 'true');
            expect(
              request.url.queryParameters['deviceId'],
              AppConstants.deviceId,
            );
            expect(request.headers['authorization'], 'Bearer access-token');
            statusUpdated = true;
            return http.Response(jsonEncode({'status': 200}), 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: ApprovedDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approved for trash'), findsOneWidget);

    await tester.tap(find.byTooltip('Move to trash'));
    await tester.pumpAndSettle();
    expect(find.text('Move document to trash?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Move to trash'));
    await tester.pumpAndSettle();

    expect(statusUpdated, isTrue);
    expect(find.text('Approved for trash'), findsNothing);
    expect(find.text('Document moved to trash.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard chart types render without errors', (
    WidgetTester tester,
  ) async {
    final graphs = GraphChartType.values
        .map(
          (type) =>
              GraphData(title: 'Chart', labels: const [], chartType: type),
        )
        .toList();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              for (final graph in graphs)
                SizedBox(
                  height: 280,
                  child: DocumentChart(data: graph, height: 260),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph detail matches the compact mobile reference layout', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(340, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const graph = GraphData(
      title: 'Document status distribution',
      labels: ['Pending', 'Approved', 'Rejected', 'Trash'],
      values: [87, 80, 15, 8],
      chartType: GraphChartType.doughnut,
      year: 2026,
    );
    int? selectedDestination;
    await tester.pumpWidget(
      MaterialApp(
        home: GraphDetailScreen(
          graph: graph,
          bottomNavigationBar: NavigationBar(
            selectedIndex: 0,
            onDestinationSelected: (index) => selectedDestination = index,
            destinations: [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                label: 'Dashboard',
              ),
              NavigationDestination(
                icon: Icon(Icons.folder_copy_outlined),
                label: 'Documents',
              ),
              NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                label: 'Audit & Reports',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Document Status Distribution'), findsOneWidget);
    final graphTitle = tester.widget<Text>(
      find.text('Document Status Distribution'),
    );
    expect(graphTitle.maxLines, 2);
    expect(
      tester.getSize(find.byType(AppBar)).height,
      greaterThanOrEqualTo(64),
    );
    expect(graphTitle.style?.color, Colors.white);
    expect(find.text('Filters'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Filters')).style?.fontSize, 14);
    expect(find.text('Doughnut chart'), findsOneWidget);
    expect(tester.getSize(find.text('Doughnut chart')).height, greaterThan(14));
    final filterCard = find.ancestor(
      of: find.text('Filters'),
      matching: find.byType(Card),
    );
    final dropdownContainers = tester
        .widgetList<Container>(
          find.descendant(of: filterCard, matching: find.byType(Container)),
        )
        .where(
          (container) => container.margin == const EdgeInsets.only(bottom: 12),
        );
    expect(dropdownContainers, hasLength(2));
    expect(find.text('Summary 2026 All months'), findsOneWidget);
    expect(find.text('Breakdown'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      tester.getSize(find.byType(DocumentChartLegend)).height,
      lessThan(24),
    );
    expect(
      tester.getRect(find.text('Trash')).right,
      lessThanOrEqualTo(tester.getRect(find.byType(DocumentChartLegend)).right),
    );
    final summaryCard = find.ancestor(
      of: find.text('Summary 2026 All months'),
      matching: find.byType(Card),
    );
    await tester.ensureVisible(find.text('Summary 2026 All months'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(summaryCard).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
    );

    await tester.tap(find.text('Breakdown'));
    await tester.pumpAndSettle();
    expect(find.text('Pending'), findsWidgets);
    expect(
      find.text(
        'Insight: Compare the top category with the overall trend to spot workload changes.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Documents'));
    expect(selectedDestination, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending screen displays API documents and notifications', (
    WidgetTester tester,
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
    var approvalRequested = false;
    var rejectionRequested = false;
    var qrEndpointRequested = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'name': 'Main Branch'},
                'department': {'name': 'IT'},
              }),
              200,
            );
          case '/Dms/branchmaster/findActiveRole':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                  {'id': 2, 'branchName': 'Other Branch'},
                ],
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(
              jsonEncode([
                {'id': 1, 'name': 'Finance'},
                {'id': 3, 'name': 'IT'},
              ]),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/2':
            return http.Response(
              jsonEncode([
                {'id': 2, 'name': 'Finance'},
                {'id': 4, 'name': 'IT'},
              ]),
              200,
            );
          case '/Dms/api/documents/pendingByBranch/1/1':
            return http.Response(
              jsonEncode([
                {
                  'id': 152,
                  'fileNo': 'dfsf',
                  'documentName': 'Quarterly report.pdf',
                  'branchName': 'Main Branch',
                  'departmentName': 'Finance',
                  'documentDetails': [
                    {
                      'id': 201,
                      'docName': 'attached-report.jpeg',
                      'status': 'PENDING',
                    },
                  ],
                },
                {
                  'id': 153,
                  'fileNo': 'annual',
                  'documentName': 'Annual plan.docx',
                  'branchName': 'Main Branch',
                  'departmentName': 'Finance',
                  'documentDetails': [
                    {
                      'id': 202,
                      'docName': 'annual-plan.docx',
                      'status': 'PENDING',
                    },
                  ],
                },
                {
                  'id': 154,
                  'fileNo': 'other-branch',
                  'documentName': 'Other Branch plan.pdf',
                  'branchName': 'Other Branch',
                  'departmentName': 'Finance',
                  'documentDetails': <Map<String, dynamic>>[],
                },
              ]),
              200,
            );
          case '/Dms/api/documents/pendingByBranch/1/3':
          case '/Dms/api/documents/pendingByBranch/2/4':
            return http.Response(jsonEncode([]), 200);
          case '/Dms/api/documents/pendingByBranch/2/2':
            return http.Response(
              jsonEncode([
                {
                  'id': 154,
                  'fileNo': 'other-branch',
                  'documentName': 'Other Branch plan.pdf',
                  'branchName': 'Other Branch',
                  'departmentName': 'Finance',
                  'documentDetails': <Map<String, dynamic>>[],
                },
              ]),
              200,
            );
          case '/Dms/api/documents/201/approval-status':
            approvalRequested = true;
            expect(request.method, 'PATCH');
            expect(request.url.queryParameters['status'], 'APPROVED');
            return http.Response('', 204);
          case '/Dms/api/documents/202/approval-status':
            rejectionRequested = true;
            expect(request.method, 'PATCH');
            expect(request.url.queryParameters['status'], 'REJECTED');
            expect(
              request.url.queryParameters['rejectionReason'],
              'NOT CORRECT',
            );
            return http.Response('', 204);
          case '/Dms/api/documents/byDocumentHeader/152/PENDING':
            return http.Response(
              jsonEncode({
                'response': {
                  'branchName': 'Main Branch',
                  'departmentName': 'IT',
                  'fileNo': 'dfsf',
                  'title': 'ddffdf',
                  'subject': 'ccfhfhg',
                  'categoryName': 'Budget Allocation Report',
                  'uploadedDate': 1783658613369,
                  'uploadedBy': {'employeeName': 'DEEVAN SINGH'},
                  'qrCodeImage': 'data:image/png;base64,iVBORw0KGgoAAA==',
                  'documentDetails': [
                    {
                      'id': 201,
                      'docName': 'dfs_Budget_Allocation_Report_2021_2.0.0.jpeg',
                      'path':
                          'Main_Branch/IT/2021/Budget_Allocation_Report/2.0.0/dfs_Budget_Allocation_Report_2021_2.0.0.jpeg',
                      'year': '2021',
                      'version': '2.0.0',
                      'status': 'PENDING',
                    },
                    {
                      'id': 202,
                      'docName': 'attached-second-report.jpeg',
                      'year': '2021',
                      'version': '2.0.0',
                      'status': 'PENDING',
                    },
                  ],
                },
              }),
              200,
            );
          case '/Dms/api/documents/documents/download/qr/152':
            qrEndpointRequested = true;
            return http.Response(
              'Internal server error',
              500,
              headers: const {'content-type': 'text/plain'},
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
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PendingDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('File No. dfsf • Finance'), findsOneWidget);
    expect(find.text('Quarterly report.pdf'), findsOneWidget);
    expect(find.text('attached-report.jpeg'), findsOneWidget);
    expect(find.text('All departments'), findsOneWidget);
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byKey(const ValueKey('branch-filter')),
          )
          .initialValue,
      '*',
    );
    expect(find.text('File No. other-branch • Finance'), findsOneWidget);
    final departmentFilter = find.byKey(const ValueKey('department-filter'));
    final initialDepartmentFilter = tester
        .widget<DropdownButtonFormField<String>>(departmentFilter);
    expect(initialDepartmentFilter.onChanged, isNull);
    expect(initialDepartmentFilter.decoration.enabled, isFalse);
    expect(
      initialDepartmentFilter.decoration.fillColor,
      const Color(0xFFE5E7EB),
    );
    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Branch').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(departmentFilter)
          .onChanged,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All branches').last);
    await tester.pumpAndSettle();
    final allBranchesDepartmentFilter = tester
        .widget<DropdownButtonFormField<String>>(departmentFilter);
    expect(allBranchesDepartmentFilter.onChanged, isNull);
    expect(allBranchesDepartmentFilter.decoration.enabled, isFalse);
    expect(
      allBranchesDepartmentFilter.decoration.fillColor,
      const Color(0xFFE5E7EB),
    );
    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Branch').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(departmentFilter)
          .onChanged,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other Branch').last);
    await tester.pumpAndSettle();
    expect(find.text('File No. other-branch • Finance'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('document-filter-search')));
    await tester.pumpAndSettle();
    expect(find.text('File No. other-branch • Finance'), findsOneWidget);
    expect(find.text('File No. dfsf • Finance'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('branch-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Branch').last);
    await tester.pumpAndSettle();
    expect(find.text('File No. other-branch • Finance'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('document-filter-search')));
    await tester.pumpAndSettle();
    expect(find.text('File No. dfsf • Finance'), findsOneWidget);
    expect(find.text('File No. annual • Finance'), findsOneWidget);
    final documentSearch = find.byKey(const ValueKey('document-search-field'));
    expect(documentSearch, findsOneWidget);
    await tester.enterText(documentSearch, 'annual');
    await tester.pumpAndSettle();
    expect(find.text('File No. dfsf • Finance'), findsNothing);
    expect(find.text('File No. annual • Finance'), findsOneWidget);
    await tester.enterText(documentSearch, '');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-type-filter')), findsNothing);
    expect(find.byKey(const ValueKey('file-name-filter')), findsNothing);
    expect(find.byKey(const ValueKey('accept-attachment-201')), findsNothing);
    expect(find.byKey(const ValueKey('reject-attachment-201')), findsNothing);
    expect(find.text('Select action'), findsNothing);
    await tester.tap(find.text('File No. dfsf • Finance'));
    await tester.pumpAndSettle();
    expect(find.text('Main Branch'), findsOneWidget);
    expect(find.text('IT'), findsOneWidget);
    expect(find.text('dfsf'), findsWidgets);
    expect(find.text('ddffdf'), findsWidgets);
    expect(find.text('ccfhfhg'), findsOneWidget);
    expect(find.text('Budget Allocation Report'), findsOneWidget);
    expect(find.text('10/07/2026'), findsOneWidget);
    expect(find.text('DEEVAN SINGH'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('QR Code'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('QR Code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR Code'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(qrEndpointRequested, isFalse);
    expect(find.text('QR code is not available.'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Attached Files'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Attached Files'), findsOneWidget);
    expect(
      find.text('dfs_Budget_Allocation_Report_2021_2.0.0.jpeg'),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('accept-attachment-201')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('accept-attachment-201')), findsOneWidget);
    expect(find.byKey(const ValueKey('reject-attachment-201')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('accept-attachment-201')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept').last);
    await tester.pumpAndSettle();
    expect(approvalRequested, isTrue);
    expect(find.text('Year: 2021'), findsNWidgets(2));
    expect(find.text('Version: 2.0.0'), findsNWidgets(2));
    expect(find.text('APPROVED'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('reject-attachment-202')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reject-attachment-202')));
    await tester.pumpAndSettle();
    expect(find.text('Rejection reason'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Reject'))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const ValueKey('rejection-reason')),
      'NOT CORRECT',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.pumpAndSettle();
    expect(rejectionRequested, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications (1 unread)'));
    await tester.pumpAndSettle();
    expect(find.text('Review needed'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'department admin pending page loads role dashboard and filters',
    (WidgetTester tester) async {
      const user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: UserRole.departmentAdmin,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
      );
      final requestedPaths = <String>{};
      final apiService = ApiService(
        client: MockClient((request) async {
          requestedPaths.add(request.url.path);
          switch (request.url.path) {
            case '/Dms/api/EmpRole/3/roles/active':
              return http.Response(
                jsonEncode({
                  'employeeId': 3,
                  'employeeName': 'Test User',
                  'employeeRole': 'DEPARTMENT ADMIN',
                  'roleNamesList': ['DEPARTMENT ADMIN'],
                  'email': 'person@example.com',
                }),
                200,
              );
            case '/Dms/api/dashboard/getAllCount/3':
              return http.Response(
                jsonEncode({'totalPendingDocumentsByDepartmentId': 2}),
                200,
              );
            case '/Dms/employee/findById/3':
              return http.Response(
                jsonEncode({
                  'name': 'Test User',
                  'email': 'person@example.com',
                  'branch': {'name': 'Main Branch'},
                  'department': {'name': 'IT'},
                }),
                200,
              );
            case '/Dms/branchmaster/findActiveRole':
              return http.Response(
                jsonEncode({
                  'response': [
                    {'id': 1, 'branchName': 'Main Branch'},
                  ],
                }),
                200,
              );
            case '/Dms/DepartmentMaster/findByBranch/1':
              return http.Response(
                jsonEncode([
                  {'id': 1, 'name': 'IT'},
                  {'id': 2, 'name': 'Finance'},
                ]),
                200,
              );
            case '/Dms/api/documents/pendingByBranch/1/1':
              return http.Response(
                jsonEncode([
                  {
                    'id': 801,
                    'fileNo': 'own-document',
                    'documentName': 'Own department document',
                    'branchDetails': {'branchName': 'Main Branch'},
                    'departmentMaster': {'departmentName': 'IT'},
                    'documentDetails': <Map<String, dynamic>>[],
                  },
                  {
                    'id': 802,
                    'fileNo': 'other-department',
                    'documentName': 'Other department document',
                    'branchDetails': {'branchName': 'Main Branch'},
                    'departmentMaster': {'departmentName': 'Finance'},
                    'documentDetails': <Map<String, dynamic>>[],
                  },
                  {
                    'id': 803,
                    'fileNo': 'other-branch',
                    'documentName': 'Other branch document',
                    'branchDetails': {'branchName': 'Other Branch'},
                    'departmentMaster': {'departmentName': 'IT'},
                    'documentDetails': <Map<String, dynamic>>[],
                  },
                ]),
                200,
              );
            case '/Dms/api/documents/pendingByBranch/1/2':
              return http.Response(
                jsonEncode([
                  {
                    'id': 802,
                    'fileNo': 'other-department',
                    'documentName': 'Other department document',
                    'branchDetails': {'branchName': 'Main Branch'},
                    'departmentMaster': {'departmentName': 'Finance'},
                    'documentDetails': <Map<String, dynamic>>[],
                  },
                ]),
                200,
              );
            case '/Dms/notifications':
              expect(request.url.queryParameters['employeeId'], '3');
              return http.Response(jsonEncode({'response': []}), 200);
            default:
              fail('Unexpected API request: ${request.url}');
          }
        }),
      );
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: PendingDocumentsScreen(user: user, apiService: apiService),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        requestedPaths,
        containsAll([
          '/Dms/api/EmpRole/3/roles/active',
          '/Dms/api/dashboard/getAllCount/3',
          '/Dms/employee/findById/3',
          '/Dms/branchmaster/findActiveRole',
          '/Dms/api/documents/pendingByBranch/1/1',
        ]),
      );
      expect(find.text('Pending: 2'), findsOneWidget);
      expect(find.text('File No. own-document • IT'), findsOneWidget);
      expect(find.text('File No. other-department • Finance'), findsOneWidget);
      expect(find.text('File No. other-branch • IT'), findsOneWidget);
      final branchFilter = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('branch-filter')),
      );
      final departmentFilter = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('department-filter')),
      );
      expect(branchFilter.initialValue, '*');
      expect(branchFilter.onChanged, isNotNull);
      expect(departmentFilter.initialValue, '*');
      expect(departmentFilter.onChanged, isNull);
      expect(departmentFilter.decoration.enabled, isFalse);
      expect(departmentFilter.decoration.fillColor, const Color(0xFFE5E7EB));
      await tester.tap(find.byKey(const ValueKey('branch-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Branch').last);
      await tester.pumpAndSettle();
      expect(requestedPaths, contains('/Dms/DepartmentMaster/findByBranch/1'));
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const ValueKey('department-filter')),
            )
            .onChanged,
        isNotNull,
      );
      await tester.tap(find.byKey(const ValueKey('department-filter')));
      await tester.pumpAndSettle();
      expect(find.text('IT'), findsOneWidget);
      expect(find.text('Finance'), findsOneWidget);
      await tester.tap(find.text('Finance').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('document-filter-search')));
      await tester.pumpAndSettle();
      expect(find.text('File No. own-document • IT'), findsNothing);
      expect(find.text('File No. other-department • Finance'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('document-filter-search')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('document-search-field')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pending screen reloads when the active role changes', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var pendingRequestCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/employee/findById/3':
            return http.Response(
              jsonEncode({
                'name': 'Test User',
                'email': 'person@example.com',
                'branch': {'name': 'Main Branch'},
              }),
              200,
            );
          case '/Dms/branchmaster/findActiveRole':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/branchmaster/findAll':
            return http.Response(
              jsonEncode({
                'response': [
                  {'id': 1, 'branchName': 'Main Branch'},
                ],
              }),
              200,
            );
          case '/Dms/DepartmentMaster/findByBranch/1':
            return http.Response(
              jsonEncode([
                {'id': 1, 'name': 'Finance'},
              ]),
              200,
            );
          case '/Dms/DepartmentMaster/findAll':
            return http.Response('[]', 200);
          case '/Dms/api/documents/pending/employee/3':
          case '/Dms/api/documents/pendingByBranch/1/1':
            pendingRequestCount++;
            return http.Response(
              jsonEncode([
                {
                  'id': 100 + pendingRequestCount,
                  'fileNo': 'role-$pendingRequestCount',
                  'documentName': 'Role $pendingRequestCount document',
                  'branchName': 'Main Branch',
                  'documentDetails': <Map<String, dynamic>>[],
                },
              ]),
              200,
            );
          case '/Dms/notifications':
            return http.Response(jsonEncode({'response': []}), 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: PendingDocumentsScreen(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Role 1 document'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: PendingDocumentsScreen(
          user: user.withRole(UserRole.branchAdmin),
          apiService: apiService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(pendingRequestCount, 2);
    expect(find.text('Role 2 document'), findsOneWidget);
    expect(find.text('Role 1 document'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ARIDOCS starts at splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ARIDOCSApp());
    expect(find.text('A R I D O C S'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Please sign in to your account'), findsOneWidget);
  });

  testWidgets('splash content can scroll on a short screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('dashboard banner leaves profile access in the app bar', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
      branchName: 'Main Branch',
      departmentName: 'IT',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DashboardHeader(user: user)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TEST ADMIN'), findsOneWidget);
    expect(find.byTooltip('Profile'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile dashboard header styling matches across roles', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final (role, heading) in [
      (UserRole.systemAdmin, 'SYSTEM OVERVIEW'),
      (UserRole.branchAdmin, 'BRANCH OVERVIEW'),
      (UserRole.departmentAdmin, 'DEPARTMENT OVERVIEW'),
      (UserRole.user, 'MY WORKSPACE'),
    ]) {
      final user = UserModel(
        email: 'person@example.com',
        name: 'Test User',
        role: role,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
        branchName: 'Main Branch',
        departmentName: 'IT',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DashboardHeader(user: user)),
        ),
      );

      expect(find.text(heading), findsOneWidget);
      expect(find.text('TEST USER'), findsOneWidget);
      expect(find.byTooltip('Profile'), findsNothing);
      expect(find.text('YOUR WORKSPACE'), findsNothing);
      expect(tester.takeException(), isNull);
    }

    tester.view.physicalSize = const Size(900, 852);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DashboardHeader(
            user: UserModel(
              email: 'person@example.com',
              name: 'Test User',
              role: UserRole.branchAdmin,
              id: 3,
              token: 'access-token',
              refreshToken: 'refresh-token',
              languageCode: 'en',
            ),
          ),
        ),
      ),
    );
    expect(find.text('YOUR WORKSPACE'), findsOneWidget);
    expect(find.text('BRANCH OVERVIEW'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system admin app header opens the profile page', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
      currentRoleId: 5,
    );
    final apiService = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/dynamic-sidebar/getAllUrlByRoles/5') {
          return http.Response(jsonEncode({'response': []}), 200);
        }
        if (request.url.path == '/Dms/employee/getImageSrc/3') {
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l0sAAAAASUVORK5CYII=',
            ),
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        if (request.url.path == '/Dms/employee/findById/3') {
          return http.Response(
            jsonEncode({
              'id': 3,
              'employeeId': 'E026',
              'email': 'admin@example.com',
              'name': 'Test Admin',
              'mobile': '1234567890',
              'role': {'role': 'ADMIN'},
            }),
            200,
          );
        }
        fail('Unexpected API request: ${request.url}');
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(user: user, apiService: apiService),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final appBarProfileButton = find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip('Profile'),
    );
    expect(appBarProfileButton, findsOneWidget);
    await tester.tap(appBarProfileButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Email address'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('main navigation switches between application modules', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 1,
      token: 'test-token',
      refreshToken: 'test-refresh',
      languageCode: 'en',
      currentRoleId: 1,
      availableRoles: [
        UserRole.user,
        UserRole.systemAdmin,
        UserRole.branchAdmin,
        UserRole.departmentAdmin,
      ],
    );
    var activeRoleName = 'USER';
    final apiService = ApiService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/Dms/employee/1/role/switch':
            activeRoleName =
                (jsonDecode(request.body)
                        as Map<String, dynamic>)['targetRoleName']
                    as String;
            return http.Response(
              jsonEncode({
                'response': {
                  'id': user.id,
                  'email': user.email,
                  'name': user.name,
                  'branch': {'name': 'Main Branch'},
                  'department': {'name': 'IT'},
                  'role': {'id': 5, 'role': activeRoleName},
                },
                'status': 200,
                'message': 'success',
              }),
              200,
            );
          case '/Dms/api/EmpRole/1/roles/active':
            return http.Response(
              jsonEncode({
                'employeeId': user.id,
                'employeeName': user.name,
                'email': user.email,
                'employeeRole': activeRoleName,
                'currentRoleId': 5,
                'branchName': 'Main Branch',
                'departmentName': 'IT',
                'roleNamesList': [
                  'USER',
                  'ADMIN',
                  'BRANCH ADMIN',
                  'DEPARTMENT ADMIN',
                ],
              }),
              200,
            );
          case '/Dms/dynamic-sidebar/getAllUrlByRoles/1':
          case '/Dms/dynamic-sidebar/getAllUrlByRoles/5':
            return http.Response(
              jsonEncode({
                'response': [
                  {
                    'appId': 'A60',
                    'name': 'Dashboard',
                    'url': '/newDash',
                    'serialNo': 1,
                    'children': [],
                  },
                  {
                    'appId': 'A14',
                    'name': 'Document',
                    'url': '#',
                    'serialNo': 2,
                    'children': [
                      {
                        'appId': 'A15',
                        'name': 'Pending',
                        'url': '/approve-documents',
                        'serialNo': 1,
                        'children': [],
                      },
                    ],
                  },
                  {
                    'appId': 'A70',
                    'name': 'Audit & Reports',
                    'url': '#',
                    'serialNo': 4,
                    'children': [
                      {
                        'appId': 'A10',
                        'name': 'Audit Form',
                        'url': '/Audit-form',
                        'serialNo': 1,
                        'children': [],
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          case '/Dms/api/documents/pending/employee/1':
          case '/Dms/api/documents/pendingByBranch/1/1':
            return http.Response(
              jsonEncode([
                {
                  'id': 152,
                  'fileNo': 'role-review',
                  'documentName': 'Quarterly Branch Review',
                  'documentDetails': <Map<String, dynamic>>[],
                },
              ]),
              200,
            );
          case '/Dms/api/documents/approved/employee/1':
          case '/Dms/api/documents/rejected/employee/1':
            return http.Response(jsonEncode([]), 200);
          default:
            fail('Unexpected API request: ${request.url}');
        }
      }),
    );
    addTearDown(apiService.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome back, Test User'), findsOneWidget);

    await tester.tap(find.byTooltip('Switch role'));
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Branch Admin'), findsOneWidget);
    expect(find.text('Department Admin'), findsOneWidget);
    expect(find.text('User'), findsWidgets);
    expect(find.byTooltip('Current role'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    await tester.tap(find.text('Department Admin').last);
    await tester.pumpAndSettle();
    expect(find.text('Switch role?'), findsOneWidget);
    expect(find.text('Switch from User to Department Admin?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(activeRoleName, 'USER');

    await tester.tap(find.byTooltip('Switch role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Department Admin').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Switch role'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Department Admin'), findsOneWidget);
    await tester.tap(find.byTooltip('Switch role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('User').last);
    await tester.pumpAndSettle();
    expect(find.text('Switch role?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Switch role'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Graphs'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly document statistics'), findsNothing);

    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a document task to continue.'), findsOneWidget);
    expect(find.text('Document'), findsOneWidget);

    await tester.tap(find.text('Audit & Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Audit Form'), findsOneWidget);
    expect(find.text('User Reports'), findsNothing);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('person@example.com'), findsOneWidget);
  });

  testWidgets('System Admin sees every desktop report sidebar link', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
      currentRoleId: 5,
    );
    final apiService = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/dynamic-sidebar/getAllUrlByRoles/5') {
          return http.Response(jsonEncode({'response': []}), 200);
        }
        return http.Response(jsonEncode({'response': []}), 200);
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(user: user, apiService: apiService),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audit & Reports'));
    await tester.pumpAndSettle();

    final sidebar = find.byKey(const ValueKey('desktop-sidebar'));
    for (final item in const [
      'Audit Form',
      'Document Reports',
      'Uploads',
      'Archived',
      'Downloaded',
      'Retrives',
      'Trash/Untrash',
      'Audits',
      'User Reports',
      "User's Details",
    ]) {
      expect(
        find.descendant(of: sidebar, matching: find.text(item)),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('change password reveals fields and confirms API success', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    Map<String, dynamic>? requestPayload;
    final apiService = ApiService(
      client: MockClient((request) async {
        requestPayload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'message': 'Password changed successfully',
            'success': true,
          }),
          200,
        );
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: ChangePasswordScreen(user: user, apiService: apiService),
      ),
    );
    final currentPassword = find.byKey(
      const ValueKey('change-password-current'),
    );
    final currentPasswordInput = find.descendant(
      of: currentPassword,
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(currentPasswordInput).obscureText, isTrue);
    await tester.tap(find.byTooltip('Show Current password'));
    await tester.pump();
    expect(tester.widget<TextField>(currentPasswordInput).obscureText, isFalse);

    await tester.enterText(currentPassword, 'old-test-password');
    await tester.enterText(
      find.byKey(const ValueKey('change-password-new')),
      'new-test-password',
    );
    await tester.enterText(
      find.byKey(const ValueKey('change-password-confirm')),
      'new-test-password',
    );
    final submitButton = find.byKey(const ValueKey('change-password-submit'));
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(requestPayload, {
      'email': 'person@example.com',
      'currentPassword': 'old-test-password',
      'newPassword': 'new-test-password',
    });
    expect(find.text('Password updated'), findsOneWidget);
    expect(
      find.text('Your password has been changed successfully.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile edits save through the employee profile endpoint', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var profileUpdateCount = 0;
    final apiService = ApiService(
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access-token');
        if (request.url.path == '/Dms/employee/getImageSrc/3') {
          expect(request.method, 'GET');
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l0sAAAAASUVORK5CYII=',
            ),
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        if (request.url.path == '/Dms/employee/findById/3') {
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode({
              'id': 3,
              'employeeId': 'E026',
              'email': 'person@example.com',
              'name': 'Test User',
              'mobile': '1234567890',
              'role': {'role': 'USER'},
            }),
            200,
          );
        }
        expect(request.url.path, '/Dms/employee/update/profile');
        expect(request.method, 'GET');
        expect(request.url.queryParameters['name'], 'Updated User');
        expect(request.url.queryParameters['email'], 'updated@example.com');
        expect(request.url.queryParameters['mobile'], '9876543210');
        expect(request.url.queryParameters.containsKey('password'), isFalse);
        profileUpdateCount++;
        return http.Response('', 200);
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            user: user,
            apiService: apiService,
            onLogout: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('profile-name-field')),
      'Updated User',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-email-field')),
      'updated@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-mobile-field')),
      '9876543210',
    );
    await tester.tap(find.byKey(const ValueKey('profile-save-button')));
    await tester.pumpAndSettle();

    expect(profileUpdateCount, 1);
    expect(find.text('Updated User'), findsOneWidget);
    expect(find.text('updated@example.com'), findsOneWidget);
    expect(find.text('9876543210'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile deactivation confirms and signs out after API success', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'person@example.com',
      name: 'Test User',
      role: UserRole.user,
      id: 71,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );
    var statusRequestCount = 0;
    var deactivated = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/employee/findById/71') {
          return http.Response(
            jsonEncode({
              'id': 71,
              'employeeId': 'E071',
              'email': user.email,
              'name': user.name,
              'role': {'role': 'USER'},
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/employee/getImageSrc/71') {
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l0sAAAAASUVORK5CYII=',
            ),
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        expect(request.method, 'PUT');
        expect(request.url.path, '/Dms/employee/updateStatus/71');
        expect(request.body, 'false');
        statusRequestCount++;
        return http.Response('', 200);
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            user: user,
            apiService: apiService,
            onLogout: () {},
            onAccountDeactivated: () => deactivated = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final deleteButton = find.byKey(
      const ValueKey('profile-delete-account-button'),
    );
    expect(find.byType(ProfileScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      deleteButton,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This will deactivate your account and sign you out. '
        'You can reactivate it the next time you sign in.',
      ),
      findsOneWidget,
    );
    expect(statusRequestCount, 0);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete account'),
      ),
    );
    await tester.pumpAndSettle();

    expect(statusRequestCount, 1);
    expect(deactivated, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login requires credentials before contacting the API', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: _testLoginScreen()));
    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter email and password'), findsOneWidget);
    expect(find.text('Please sign in to your account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'remembered credentials are restored and removed when unchecked',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(780, 1560);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final credentialStore = _MemoryCredentialStore(
        const SavedCredentials(email: 'person@example.com', password: 'secret'),
      );
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(credentialStore: credentialStore)),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      expect(
        tester.widget<TextField>(fields.at(0)).controller!.text,
        'person@example.com',
      );
      expect(tester.widget<TextField>(fields.at(1)).controller!.text, 'secret');
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('remember-login-checkbox')),
            )
            .value,
        isTrue,
      );

      await tester.ensureVisible(
        find.byKey(const ValueKey('remember-login-checkbox')),
      );
      await tester.tap(find.byKey(const ValueKey('remember-login-checkbox')));
      await tester.pumpAndSettle();

      expect(credentialStore.credentials, isNull);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('remember-login-checkbox')),
            )
            .value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'successful login saves credentials when remember me is enabled',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(780, 1560);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final credentialStore = _MemoryCredentialStore();
      final apiService = ApiService(
        client: MockClient((request) async {
          if (request.url.path == '/Dms/auth/login') {
            return http.Response(
              jsonEncode({
                'token': 'access-token',
                'refreshToken': 'refresh-token',
                'roles': 'USER',
                'id': 71,
                'name': 'Test User',
                'isActive': true,
              }),
              200,
            );
          }
          if (request.url.path == '/Dms/api/EmpRole/71/roles/active') {
            return http.Response(
              jsonEncode({
                'employeeId': 71,
                'email': 'person@example.com',
                'employeeName': 'Test User',
                'employeeRole': 'USER',
                'currentRoleId': 4,
                'roleNamesList': ['USER'],
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );
      addTearDown(apiService.close);

      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            apiService: apiService,
            credentialStore: credentialStore,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('remember-login-checkbox')),
      );
      await tester.tap(find.byKey(const ValueKey('remember-login-checkbox')));
      await tester.pumpAndSettle();
      await _submitLoginForm(tester);
      await tester.pumpAndSettle();

      expect(credentialStore.credentials?.email, 'person@example.com');
      expect(credentialStore.credentials?.password, 'password');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('inactive login response shows a helpful dialog', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var failureMessage = 'Your account is inactive. Contact the administrator.';
    final apiService = ApiService(
      client: MockClient(
        (_) async =>
            http.Response(jsonEncode({'message': failureMessage}), 401),
      ),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(home: _testLoginScreen(apiService: apiService)),
    );
    await _submitLoginForm(tester);

    expect(find.text('Account inactive'), findsOneWidget);
    expect(
      find.text(
        'Your account is currently deactivated. Please contact your '
        'organization administrator or IT support to restore access.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid credentials show a clear sign-in dialog', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiService = ApiService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Invalid username or password'}),
          401,
        ),
      ),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(home: _testLoginScreen(apiService: apiService)),
    );
    await _submitLoginForm(tester);

    expect(find.text('Sign-in unsuccessful'), findsOneWidget);
    expect(
      find.text(
        'The email or password is incorrect. Check your details and try '
        'again. Passwords are case-sensitive.',
      ),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inactive login prompts and reactivates before role selection', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var statusUpdated = false;
    var activeRoleRequested = false;
    final apiService = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'access-token',
              'refreshToken': 'refresh-token',
              'roles': 'USER',
              'id': 71,
              'name': 'Test User',
              'isActive': false,
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/employee/updateStatus/71') {
          expect(request.method, 'PUT');
          expect(request.body, 'true');
          statusUpdated = true;
          return http.Response('', 200);
        }
        expect(request.url.path, '/Dms/api/EmpRole/71/roles/active');
        activeRoleRequested = true;
        return http.Response(
          jsonEncode({
            'employeeId': 71,
            'email': 'person@example.com',
            'employeeName': 'Test User',
            'employeeRole': 'USER',
            'currentRoleId': 4,
            'roleNamesList': ['USER', 'BRANCH ADMIN'],
          }),
          200,
        );
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(home: _testLoginScreen(apiService: apiService)),
    );
    await _submitLoginForm(tester);

    expect(find.text('Activate your account?'), findsOneWidget);
    expect(statusUpdated, isFalse);
    await tester.tap(find.text('Yes, activate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(statusUpdated, isTrue);
    expect(activeRoleRequested, isTrue);
    expect(find.text('Choose your role'), findsOneWidget);
    expect(find.text('Branch Admin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login skips role selection when only one role is available', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiService = ApiService(
      client: MockClient((request) async {
        if (request.url.path == '/Dms/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'access-token',
              'refreshToken': 'refresh-token',
              'roles': 'USER',
              'id': 71,
              'name': 'Test User',
              'isActive': true,
            }),
            200,
          );
        }
        if (request.url.path == '/Dms/api/EmpRole/71/roles/active') {
          return http.Response(
            jsonEncode({
              'employeeId': 71,
              'email': 'person@example.com',
              'employeeName': 'Test User',
              'employeeRole': 'USER',
              'currentRoleId': 4,
              'roleNamesList': ['USER'],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    addTearDown(apiService.close);

    await tester.pumpWidget(
      MaterialApp(home: _testLoginScreen(apiService: apiService)),
    );
    await _submitLoginForm(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Choose your role'), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login stays usable on a compact mobile screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: _testLoginScreen()));

    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Solution for Generation Next'), findsOneWidget);
    expect(find.byIcon(Icons.login_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login links open both legal documents', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: _testLoginScreen()));
    await tester.ensureVisible(find.text('Privacy Policy'));
    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();

    expect(find.byType(LegalDocumentsScreen), findsOneWidget);
    expect(find.text('Last updated: December 10, 2026'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Security and network connections'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Security and network connections'), findsOneWidget);
    expect(tester.takeException(), isNull);

    Navigator.of(tester.element(find.text('Privacy Policy'))).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Terms & Conditions'));
    await tester.tap(find.text('Terms & Conditions'));
    await tester.pumpAndSettle();

    expect(find.byType(LegalDocumentsScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Documents and acceptable use'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Documents and acceptable use'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'login hides its large branding when the keyboard resizes the screen',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(home: _testLoginScreen()));
      expect(
        find.text('Document & Data Flow\nManagement System'),
        findsOneWidget,
      );

      tester.view.physicalSize = const Size(390, 540);
      await tester.pumpAndSettle();

      expect(
        find.text('Document & Data Flow\nManagement System'),
        findsNothing,
      );
      expect(find.byType(TextField), findsNWidgets(3));
      expect(find.text('Login'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('login form keeps its size when the keyboard opens', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: _testLoginScreen()));
    await tester.pumpAndSettle();
    final label = find.text('Please sign in to your account');
    final widthBefore = tester.getRect(label).width;
    final topBefore = tester.getRect(label).top;

    tester.view.physicalSize = const Size(390, 540);
    await tester.pumpAndSettle();

    expect(tester.getRect(label).width, widthBefore);
    expect(tester.getRect(label).top, lessThan(topBefore));
    expect(tester.takeException(), isNull);
  });

  testWidgets('login keeps keyboard focus when the viewport resizes', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: _testLoginScreen()));
    final emailField = find.byType(TextField).first;
    await tester.tap(emailField);
    await tester.pump();
    final focusedNode = FocusManager.instance.primaryFocus;
    expect(focusedNode, isNotNull);

    tester.view.physicalSize = const Size(390, 540);
    await tester.pumpAndSettle();

    expect(FocusManager.instance.primaryFocus, same(focusedNode));
    await tester.enterText(emailField, 'person@example.com');
    expect(
      tester.widget<TextField>(emailField).controller?.text,
      'person@example.com',
    );
    expect(FocusManager.instance.primaryFocus, same(focusedNode));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard cards fit larger text on narrow screens', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: Scaffold(
            body: NumbersDashboard(
              metrics: const [
                DashboardMetric('Total Pending Users', 3, '', 0xFFD98A00),
                DashboardMetric('Total Departments', 29, '', 0xFF7C3AED),
              ],
              onMetricTap: (_) {},
              languageCode: 'en',
              translate: (text) async => text,
            ),
          ),
        ),
      ),
    );

    final label = find.text('Total Pending Users');
    final card = find.ancestor(of: label, matching: find.byType(Card)).first;
    expect(label, findsOneWidget);
    expect(
      tester.getRect(label).bottom,
      lessThanOrEqualTo(tester.getRect(card).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard stat cards have a compact mobile height', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NumbersDashboard(
            metrics: const [
              DashboardMetric('Total Users', 33, '', 0xFF2563EB),
              DashboardMetric('Total Pending Users', 3, '', 0xFFD98A00),
            ],
            onMetricTap: (_) {},
            languageCode: 'en',
            translate: (text) async => text,
          ),
        ),
      ),
    );

    final card = tester.getRect(find.byType(Card).first);
    expect(card.height, 132);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard cards stay compact at medium screen widths', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(540, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NumbersDashboard(
            metrics: const [
              DashboardMetric('Total Users', 33, '', 0xFF2563EB),
              DashboardMetric('Total Pending Users', 3, '', 0xFFD98A00),
            ],
            onMetricTap: (_) {},
            languageCode: 'en',
            translate: (text) async => text,
          ),
        ),
      ),
    );

    final card = tester.getRect(find.byType(Card).first);
    expect(card.height, 132);
    expect(tester.takeException(), isNull);
  });

  testWidgets('archival dashboard shares the home dashboard card layout', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
        final path = request.url.path;
        if (path.endsWith('/api/EmpRole/3/roles/active')) {
          return http.Response(
            jsonEncode({
              'employeeId': 3,
              'employeeRole': 'SYSTEM_ADMIN',
              'email': 'person@example.com',
            }),
            200,
          );
        }
        if (path.endsWith('/p5/apis/counts')) {
          return http.Response(jsonEncode({'totalPolicies': 5}), 200);
        }
        if (path.endsWith('/retention-policy/findAll')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'branchName': 'Central',
                'departmentName': 'Finance',
                'status': 'Active',
              },
              {
                'id': 2,
                'branchName': 'North',
                'departmentName': 'Legal',
                'status': 'Waiting',
              },
            ]),
            200,
          );
        }
        if (path.endsWith('/api/dashboard/getAllCount/3')) {
          return http.Response(jsonEncode({'totalUsers': 1}), 200);
        }
        if (path.endsWith('/branchmaster/findAll')) {
          return http.Response(
            jsonEncode({
              'response': [
                {'id': 1, 'branchName': 'Central'},
                {'id': 2, 'branchName': 'North'},
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/DepartmentMaster/findAll')) {
          return http.Response(
            jsonEncode({
              'response': [
                {'id': 10, 'departmentName': 'Finance'},
                {'id': 11, 'departmentName': 'Legal'},
              ],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'response': []}), 200);
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ArchivalScreen(user: user, apiService: service),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DashboardHeader), findsOneWidget);
    final tile = find.byKey(const ValueKey('archival-stat-Total policies'));
    expect(tile, findsOneWidget);
    expect(tester.widget<StatCard>(tile).metric.label, 'Total policies');
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(132));

    final branchFilter = find.byKey(const ValueKey('archival-filter-branch'));
    await tester.tap(branchFilter);
    await tester.pumpAndSettle();
    expect(find.text('Central'), findsWidgets);
    expect(find.text('North'), findsWidgets);
    await tester.tap(find.text('Central').last);
    await tester.pumpAndSettle();

    final departmentFilter = find.byKey(
      const ValueKey('archival-filter-department'),
    );
    await tester.tap(departmentFilter);
    await tester.pumpAndSettle();
    expect(find.text('Finance'), findsWidgets);
    expect(find.text('Legal'), findsWidgets);
    await tester.tap(find.text('Finance').last);
    await tester.pumpAndSettle();
    expect(find.text('Finance'), findsWidgets);
    expect(find.text('Showing 1 of 2'), findsOneWidget);

    final statusFilter = find.byKey(const ValueKey('archival-filter-status'));
    await tester.tap(statusFilter);
    await tester.pumpAndSettle();
    expect(find.text('Active'), findsWidgets);
    expect(find.text('Waiting'), findsWidgets);
    await tester.tap(find.text('Waiting').last);
    await tester.pumpAndSettle();
    expect(find.text('Showing 0 of 2'), findsOneWidget);

    await tester.tap(find.text('Policy'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('archival-policy-search-toggle')),
    );
    await tester.pumpAndSettle();
    final policySearch = find.byKey(const ValueKey('archival-policy-search'));
    await tester.enterText(policySearch, 'Legal');
    await tester.pumpAndSettle();

    expect(find.text('North'), findsOneWidget);
    expect(find.text('Central'), findsNothing);
    await tester.ensureVisible(find.text('Add policy'));
    await tester.tap(find.text('Add policy'));
    await tester.pumpAndSettle();
    final policyType = find.byKey(const ValueKey('archival-policy-type'));
    expect(policyType, findsOneWidget);
    await tester.tap(policyType);
    await tester.pumpAndSettle();
    expect(find.text('File Retention Policy'), findsAtLeastNWidgets(1));
    expect(find.text('Data Retention Policy'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('Data Retention Policy').last);
    await tester.pumpAndSettle();
    expect(find.text('Data Retention Policy'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard stats and charts tabs use the reference colors', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.branchAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardContent(user: user, role: UserRole.branchAdmin),
        ),
      ),
    );

    final selector = tester.widget<SegmentedButton<bool>>(
      find.byType(SegmentedButton<bool>),
    );
    expect(
      selector.style?.backgroundColor?.resolve({WidgetState.selected}),
      AppColors.accent,
    );
    expect(
      selector.style?.backgroundColor?.resolve(<WidgetState>{}),
      Colors.white,
    );
    expect(
      selector.style?.foregroundColor?.resolve({WidgetState.selected}),
      Colors.white,
    );
    expect(
      selector.style?.foregroundColor?.resolve(<WidgetState>{}),
      AppColors.textPrimary,
    );
    expect(selector.showSelectedIcon, isTrue);
    expect(find.text('Numbers'), findsOneWidget);
    expect(find.text('Graphs'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('trash dashboard metrics use the red accent', () {
    const counts = DashboardCounts({
      'trashtotaldoc': 5,
      'trashtotaldocbybranch': 5,
      'trashtotaldocbydepartment': 5,
    });
    const service = DashboardService();
    for (final role in [
      UserRole.systemAdmin,
      UserRole.branchAdmin,
      UserRole.departmentAdmin,
    ]) {
      final metric = service
          .metricsFor(role, counts)
          .singleWhere((item) => item.label == 'Trash Documents');
      expect(metric.color, AppColors.trash.toARGB32());
    }
  });

  testWidgets('logout requires confirmation before leaving the app', (
    WidgetTester tester,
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
      client: MockClient(
        (_) async => http.Response(jsonEncode({'response': []}), 200),
      ),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(user: user, apiService: service),
        builder: (context, child) =>
            ChatbotOverlayHost(child: child ?? const SizedBox.shrink()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Profile'),
      ),
    );
    await tester.pumpAndSettle();
    final logout = find.byKey(const ValueKey('profile-logout-button'));
    await tester.scrollUntilVisible(
      logout,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(logout);
    await tester.pumpAndSettle();
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsOneWidget);
    expect(find.text('Are you sure you want to log out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chat bubble can be moved, hidden, and restored in Profile', (
    WidgetTester tester,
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
      client: MockClient(
        (_) async => http.Response(jsonEncode({'response': []}), 200),
      ),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(user: user, apiService: service),
        builder: (context, child) =>
            ChatbotOverlayHost(child: child ?? const SizedBox.shrink()),
      ),
    );
    await tester.pumpAndSettle();

    final bubble = find.byKey(const ValueKey('floating-chat-button'));
    expect(
      tester.getRect(bubble).right,
      closeTo(tester.getSize(find.byType(ChatbotOverlayHost)).width - 16, 1),
    );
    final initialCenter = tester.getCenter(bubble);
    await tester.drag(bubble, const Offset(70, -80));
    await tester.pumpAndSettle();
    expect(tester.getCenter(bubble), isNot(initialCenter));

    unawaited(
      Navigator.of(tester.element(find.byType(AppShell))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              const Scaffold(body: Center(child: Text('Detail page'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Detail page'), findsOneWidget);
    expect(bubble, findsOneWidget);
    Navigator.of(tester.element(find.text('Detail page'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Profile'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
    expect(find.byType(ProfileScreen), findsOneWidget);
    final toggle = find.byKey(const ValueKey('profile-chat-bubble-toggle'));
    await tester.scrollUntilVisible(
      toggle,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(bubble, findsNothing);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('Talk to ARI chatbot'), findsOneWidget);
    expect(bubble, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reference header appears on main screens for every role', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = ApiService(
      client: MockClient(
        (_) async => http.Response(jsonEncode({'response': []}), 200),
      ),
    );
    addTearDown(service.close);

    for (final role in UserRole.values) {
      final user = UserModel(
        email: 'admin@example.com',
        name: 'Test Admin',
        role: role,
        id: 3,
        token: 'access-token',
        refreshToken: 'refresh-token',
        languageCode: 'en',
        currentRoleId: 5,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AppShell(user: user, apiService: service),
          builder: (context, child) =>
              ChatbotOverlayHost(child: child ?? const SizedBox.shrink()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        ChatbotOverlayController.configuration.value?.isVisible,
        isTrue,
        reason: role.name,
      );
      expect(ChatbotOverlayController.isChatScreenOpen.value, isFalse);

      final titleFinder = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Dashboard'),
      );
      expect(tester.widget<Text>(titleFinder).style?.color, Colors.white);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        AppColors.primary,
      );
      expect(find.text('Switch Role'), findsOneWidget);
      expect(find.byTooltip('Switch role'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Profile'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Notifications'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Logout'), findsNothing);
      expect(
        find.byKey(const ValueKey('floating-chat-button')),
        findsOneWidget,
        reason: role.name,
      );
    }

    final systemAdmin = UserModel(
      email: 'admin@example.com',
      name: 'Test Admin',
      role: UserRole.systemAdmin,
      id: 3,
      token: 'access-token',
      refreshToken: 'refresh-token',
      languageCode: 'en',
      currentRoleId: 5,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(user: systemAdmin, apiService: service),
        builder: (context, child) =>
            ChatbotOverlayHost(child: child ?? const SizedBox.shrink()),
      ),
    );
    await tester.pumpAndSettle();

    for (final destination in ['Documents', 'Audit & Reports', 'Archival']) {
      final navigationItem = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(destination),
      );
      await tester.tap(navigationItem);
      await tester.pumpAndSettle();

      final titleFinder = find.descendant(
        of: find.byType(AppBar),
        matching: find.text(destination),
      );
      expect(tester.widget<Text>(titleFinder).style?.color, Colors.white);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        AppColors.primary,
      );
      expect(find.byTooltip('Switch role'), findsOneWidget);
      expect(find.byTooltip('Profile'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Notifications'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Logout'), findsNothing);
      expect(
        find.byKey(const ValueKey('floating-chat-button')),
        findsOneWidget,
        reason: destination,
      );
    }

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Dashboard'),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
      AppColors.primary,
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Dashboard'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
