import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../core/constants/app_constants.dart';
import '../../models/dashboard_model.dart';
import '../../models/document_model.dart';
import '../../models/pending_document_detail.dart';
import '../../models/role_menu_item.dart';
import '../../models/user_model.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class EmployeeReportFile {
  const EmployeeReportFile({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  void close() => _client.close();

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}${AppConstants.loginPath}',
    );
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
              'deviceId': AppConstants.deviceId,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not connect to the login server: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Login failed'),
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['token'] == null ||
        decoded['token'].toString().isEmpty) {
      throw ApiException(
        _responseError(response, 'The login response did not contain a token'),
      );
    }
    if (decoded['refreshToken'] == null ||
        decoded['refreshToken'].toString().isEmpty) {
      throw const ApiException(
        'The login response did not contain a refresh token.',
      );
    }

    final rawRole = (decoded['roles'] ?? decoded['role'])
        ?.toString()
        .trim()
        .toUpperCase();
    const acceptedRoles = {
      'SYSTEM ADMIN',
      'SYSTEM_ADMIN',
      'SYSTEMADMIN',
      'ADMIN',
      'BRANCH ADMIN',
      'BRANCH_ADMIN',
      'BRANCHADMIN',
      'DEPARTMENT ADMIN',
      'DEPARTMENT_ADMIN',
      'DEPARTMENTADMIN',
      'USER',
    };
    if (rawRole == null || !acceptedRoles.contains(rawRole)) {
      throw const ApiException(
        'The login response did not contain a recognized account role.',
      );
    }

    final responseEmail =
        decoded['email'] ?? decoded['username'] ?? decoded['sub'];
    if (responseEmail != null &&
        responseEmail.toString().trim().toLowerCase() !=
            email.trim().toLowerCase()) {
      throw const ApiException(
        'The login response account does not match the entered email.',
      );
    }

    final id = decoded['id'] ?? decoded['employeeId'];
    if (id == null || (int.tryParse(id.toString()) ?? 0) <= 0) {
      throw const ApiException(
        'The login response did not contain a valid account ID.',
      );
    }
    return UserModel.fromJson(decoded, fallbackEmail: email.trim());
  }

  Future<UserModel> getActiveRole({required UserModel user}) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/EmpRole/${user.id}/roles/active',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Authorization': _authorizationHeader(user),
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not load the active account role: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not load the active role'),
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        _responseError(response, 'Invalid active role response'),
      );
    }

    final employeeId = decoded['employeeId'];
    if (employeeId == null || int.tryParse(employeeId.toString()) != user.id) {
      throw const ApiException(
        'The active role response does not match the signed-in employee.',
      );
    }
    final email = decoded['email']?.toString();
    if (email != null &&
        email.trim().toLowerCase() != user.email.toLowerCase()) {
      throw const ApiException(
        'The active role response does not match the signed-in email.',
      );
    }
    final roleName = decoded['employeeRole']?.toString();
    if (roleName == null || UserModel.parseRole(roleName) == null) {
      throw const ApiException(
        'The active role response did not contain a recognized role.',
      );
    }

    try {
      final roleNames = decoded['roleNamesList'];
      final roleNamesList = roleNames is List
          ? roleNames.map((role) => role.toString())
          : const <String>[];
      final activeRole = decoded['employeeRole'];
      final activeRoleMap = activeRole is Map<String, dynamic>
          ? activeRole
          : null;
      final currentRoleId = int.tryParse(
        '${decoded['currentRoleId'] ?? decoded['currRoleId'] ?? decoded['employeeRoleId'] ?? decoded['roleId'] ?? activeRoleMap?['id']}',
      );
      return user.withActiveRole(
        roleName: roleName,
        employeeName: decoded['employeeName']?.toString(),
        branchName: decoded['branchName']?.toString(),
        departmentName: decoded['departmentName']?.toString(),
        currentRoleId: currentRoleId,
        roleNames: roleNamesList,
      );
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<UserModel> switchRole({
    required UserModel user,
    required UserRole targetRole,
  }) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/employee/${user.id}/role/switch',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({'targetRoleName': _apiRoleName(targetRole)}),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not switch account role: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not switch account role'),
      );
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['response'] is! Map<String, dynamic>) {
      throw ApiException(
        _responseError(response, 'Invalid role switch response'),
      );
    }

    final payload = decoded['response'] as Map<String, dynamic>;
    final employeeId = payload['id'];
    if (employeeId == null || int.tryParse(employeeId.toString()) != user.id) {
      throw const ApiException(
        'The role switch response does not match the signed-in employee.',
      );
    }
    final email = payload['email']?.toString();
    if (email != null &&
        email.trim().toLowerCase() != user.email.toLowerCase()) {
      throw const ApiException(
        'The role switch response does not match the signed-in account.',
      );
    }
    final role = payload['role'];
    final roleName = role is Map<String, dynamic>
        ? role['role']?.toString()
        : null;
    if (roleName == null || UserModel.parseRole(roleName) != targetRole) {
      throw const ApiException(
        'The server did not confirm the requested account role.',
      );
    }

    final branch = payload['branch'];
    final department = payload['department'];
    final roleId = role is Map<String, dynamic> ? role['id'] : null;
    final switchedUser = user.withRole(
      targetRole,
      currentRoleId: roleId == null ? null : int.tryParse('$roleId'),
      branchName: branch is Map<String, dynamic>
          ? branch['name']?.toString()
          : null,
      departmentName: department is Map<String, dynamic>
          ? department['name']?.toString()
          : null,
    );
    final activeUser = await getActiveRole(user: switchedUser);
    if (activeUser.role != targetRole) {
      throw const ApiException(
        'The active role did not update to the requested account role.',
      );
    }
    return activeUser;
  }

  Future<List<RoleMenuItem>> getRoleNavigation({
    required UserModel user,
  }) async {
    final roleId = user.currentRoleId;
    if (roleId == null || roleId <= 0) {
      throw const ApiException(
        'Cannot load role navigation without a valid active role ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/dynamic-sidebar/getAllUrlByRoles/$roleId',
      const {},
    );
    try {
      return RoleMenuItem.parseResponse(response);
    } on FormatException catch (error) {
      throw ApiException('Could not read role navigation: ${error.message}');
    }
  }

  Future<DashboardCounts> getDashboardCounts({required UserModel user}) async {
    final uri =
        Uri.parse(
          '${AppConstants.apiBaseUrl}/api/dashboard/getAllCount/${user.id}',
        ).replace(
          queryParameters: {
            'employeeId': '${user.id}',
            'deviceId': AppConstants.deviceId,
          },
        );
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not load dashboard counts: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not load dashboard counts'),
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        _responseError(response, 'Invalid dashboard response'),
      );
    }
    try {
      return DashboardCounts.fromResponse(decoded);
    } on FormatException catch (error) {
      throw ApiException('Could not read dashboard counts: ${error.message}');
    }
  }

  Future<Map<String, dynamic>> getArchivalCounts({
    required UserModel user,
  }) async {
    final response = await _getApiJson(user, '/p5/apis/counts', const {});
    if (response is Map) {
      return Map<String, dynamic>.from(response);
    }
    if (response is List) {
      return {'items': response};
    }
    throw const ApiException('Invalid archival counts response.');
  }

  Future<List<Map<String, dynamic>>> getRetentionPolicies({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/retention-policy/findAllByFilter',
      const {},
    );
    if (response is List) {
      return response
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
    }
    if (response is Map) {
      for (final key in const ['response', 'data', 'items', 'policies']) {
        final value = response[key];
        if (value is List) {
          return value
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList(growable: false);
        }
      }
    }
    throw const ApiException('Invalid retention policy response.');
  }

  Future<List<Map<String, dynamic>>> getAllRetentionPolicies({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/retention-policy/findAll',
      const {},
    );
    return _responseRows(response, 'retention policies');
  }

  Future<void> createRetentionPolicy({
    required UserModel user,
    required Map<String, dynamic> policy,
  }) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/retention-policy/createNew',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode(policy),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not create retention policy: $error');
    }
    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        decoded is Map<String, dynamic>
            ? decoded['message']?.toString() ??
                  _responseError(response, 'Could not create retention policy')
            : _responseError(response, 'Could not create retention policy'),
      );
    }
  }

  Future<void> updateRetentionPolicy({
    required UserModel user,
    required int policyId,
    required Map<String, dynamic> policy,
  }) async {
    if (policyId <= 0) {
      throw const ApiException('This policy does not have a valid ID.');
    }
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/retention-policy/updateNewPolicy/$policyId',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode(policy),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not update retention policy: $error');
    }
    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        decoded is Map<String, dynamic>
            ? decoded['message']?.toString() ??
                  _responseError(response, 'Could not update retention policy')
            : _responseError(response, 'Could not update retention policy'),
      );
    }
  }

  Future<void> restoreArchivedDocument({
    required UserModel user,
    required int documentId,
  }) async {
    if (documentId <= 0) {
      throw const ApiException(
        'This archived document does not include a valid restore ID.',
      );
    }
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/p5/apis/restoreBulk/$documentId',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: 'null',
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not restore archived document: $error');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final decoded = _decodeResponse(response);
    throw ApiException(
      decoded is Map<String, dynamic>
          ? decoded['message']?.toString() ??
                _responseError(response, 'Could not restore archived document')
          : _responseError(response, 'Could not restore archived document'),
    );
  }

  Future<DashboardApiData> getDashboardGraphsData({
    required UserModel user,
    required int year,
  }) async {
    final results = await Future.wait([
      _getApiJson(user, '/api/documents/monthly-total', {
        'startDate': _dateTime(year, 1, 1, '00:00:00'),
        'endDate': _dateTime(year, 12, 31, '23:59:59'),
      }),
      _getApiJson(user, '/api/documents/top-file-types', const {}),
      _getApiJson(user, '/api/documents/top-branches-summary', {
        'startDate': _dateTime(year, 1, 1, '00:00:00'),
        'endDate': _dateTime(year, 12, 31, '23:59:59'),
      }),
      _getApiJson(user, '/employee/status-count-by-year', const {}),
    ]);

    final employeeRows = _objectRows(results[3]);
    final availableYears = {
      ...employeeRows.map((row) => int.tryParse('${row['year']}')),
      ..._objectRows(results[1]).map((row) => int.tryParse('${row['year']}')),
    }.whereType<int>().toList()..sort();
    final graphs = <GraphData>[
      _monthlyGraph(results[0] as Map<String, dynamic>, year),
      _topBranchesGraph(results[2] as Map<String, dynamic>, year),
      _fileTypeGraph(results[1], year),
      _employeeStatusGraph(employeeRows, year),
    ];
    return DashboardApiData(
      graphs: List.unmodifiable(graphs),
      availableYears: List.unmodifiable(availableYears),
    );
  }

  Future<List<GraphData>> getMonthlyDocumentGraphs({
    required UserModel user,
    required int year,
  }) async {
    final response = await _getApiJson(user, '/api/documents/monthly-total', {
      'startDate': _dateTime(year, 1, 1, '00:00:00'),
      'endDate': _dateTime(year, 12, 31, '23:59:59'),
    });
    if (response is! Map<String, dynamic>) {
      throw const ApiException('Invalid monthly documents response.');
    }
    return [_monthlyGraph(response, year)];
  }

  Future<EmployeeProfile> getEmployeeProfile({required UserModel user}) async {
    final response = await _getApiJson(
      user,
      '/employee/findById/${user.id}',
      const {},
    );
    if (response is! Map<String, dynamic>) {
      throw const ApiException('Invalid employee profile response.');
    }
    final profile = EmployeeProfile.fromJson(response);
    if (profile.email.isNotEmpty &&
        profile.email.toLowerCase() != user.email.toLowerCase()) {
      throw const ApiException(
        'The employee profile does not match the signed-in account.',
      );
    }
    return profile;
  }

  Future<Uint8List> getEmployeeImage({required UserModel user}) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/employee/getImageSrc/${user.id}',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'image/*, application/json, application/octet-stream',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not load the employee image: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not load the employee image'),
        statusCode: response.statusCode,
      );
    }

    final rawBytes = response.bodyBytes;
    if (_isImageData(rawBytes)) return rawBytes;

    final body = utf8.decode(rawBytes, allowMalformed: true).trim();
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      decoded = body;
    }
    final image = _imageBytesFromPayload(decoded);
    if (image != null) return image;
    throw const ApiException(
      'The employee image response did not contain a supported image.',
    );
  }

  Uint8List? _imageBytesFromPayload(dynamic payload) {
    if (payload is String) {
      var value = payload.trim();
      if (value.startsWith('data:')) {
        final separator = value.indexOf(',');
        if (separator < 0 ||
            !value.substring(0, separator).toLowerCase().endsWith(';base64')) {
          return null;
        }
        value = value.substring(separator + 1);
      }
      try {
        final bytes = base64Decode(value);
        return _isImageData(bytes) ? bytes : null;
      } on FormatException {
        return null;
      }
    }
    if (payload is Map<String, dynamic>) {
      for (final key in const [
        'imageSrc',
        'image',
        'imageData',
        'profileImage',
        'photo',
        'fileContent',
        'data',
        'response',
      ]) {
        if (!payload.containsKey(key)) continue;
        final bytes = _imageBytesFromPayload(payload[key]);
        if (bytes != null) return bytes;
      }
    }
    return null;
  }

  bool _isImageData(List<int> bytes) {
    final png =
        bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a;
    final jpeg =
        bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff;
    final gif =
        bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38;
    final webp =
        bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    return png || jpeg || gif || webp;
  }

  Future<void> updateEmployeeProfile({
    required UserModel user,
    required String employeeCode,
    required String name,
    required String email,
    required String mobile,
  }) async {
    final normalizedEmployeeCode = employeeCode.trim();
    final normalizedName = name.trim();
    final normalizedEmail = email.trim();
    final normalizedMobile = mobile.trim();
    if (normalizedEmployeeCode.isEmpty ||
        normalizedName.isEmpty ||
        normalizedEmail.isEmpty ||
        normalizedMobile.isEmpty) {
      throw const ApiException(
        'Name, email, mobile, and employee ID are required.',
      );
    }

    final uri = Uri.parse('${AppConstants.apiBaseUrl}/employee/update/profile')
        .replace(
          queryParameters: {
            'id': user.id.toString(),
            'employeeId': normalizedEmployeeCode,
            'name': normalizedName,
            'email': normalizedEmail,
            'username': normalizedEmail,
            'mobile': normalizedMobile,
            'deviceId': AppConstants.deviceId,
          },
        );
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not update the employee profile: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not update the employee profile'),
      );
    }
  }

  Future<void> changePassword({
    required UserModel user,
    required String currentPassword,
    required String newPassword,
  }) async {
    final normalizedEmail = user.email.trim();
    if (normalizedEmail.isEmpty ||
        currentPassword.isEmpty ||
        newPassword.isEmpty) {
      throw const ApiException('Email and all password fields are required.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/change-password',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'email': normalizedEmail,
              'currentPassword': currentPassword,
              'newPassword': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not change the password: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _decodeResponse(response);
      final responseMessage = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        responseMessage ??
            _responseError(response, 'Could not change password'),
        statusCode: response.statusCode,
      );
    }

    final body = response.body.trim();
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      if (body.toLowerCase().contains('password changed successfully')) {
        return;
      }
      throw ApiException(
        'The password service returned an unexpected response: $body',
      );
    }

    if (decoded is Map<String, dynamic>) {
      final responseMessage = decoded['message']?.toString();
      if (decoded['success']?.toString().toLowerCase() == 'false') {
        throw ApiException(responseMessage ?? 'Could not change password.');
      }
      if (decoded['success']?.toString().toLowerCase() == 'true' ||
          responseMessage?.toLowerCase().contains(
                'password changed successfully',
              ) ==
              true) {
        return;
      }
      throw ApiException(
        responseMessage ??
            'The password service did not confirm the password change.',
      );
    }

    if (decoded is String &&
        decoded.toLowerCase().contains('password changed successfully')) {
      return;
    }
    throw const ApiException(
      'The password service did not confirm the password change.',
    );
  }

  Future<void> updateEmployeeStatus({
    required UserModel user,
    required bool isActive,
  }) async {
    if (user.id <= 0) {
      throw const ApiException(
        'The account does not include a valid employee ID.',
      );
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/employee/updateStatus/${user.id}',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode(isActive),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not update the account status: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not update the account status'),
        statusCode: response.statusCode,
      );
    }
  }

  Future<List<AppNotification>> getNotifications({
    required UserModel user,
  }) async {
    final response = await _getApiJson(user, '/notifications', {
      'employeeId': '${user.id}',
    });
    final items = response is Map<String, dynamic>
        ? response['response']
        : response;
    if (items is! List) {
      throw const ApiException('Invalid notifications response.');
    }
    return items
        .whereType<Map<String, dynamic>>()
        .map(AppNotification.fromJson)
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getDepartments({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/DepartmentMaster/findAll',
      const {},
    );
    return _responseRows(response, 'departments');
  }

  Future<List<Map<String, dynamic>>> getDepartmentsByBranch({
    required UserModel user,
    required String branchId,
  }) async {
    final id = branchId.trim();
    if (id.isEmpty) {
      throw const ApiException('Select a branch to load its departments.');
    }
    final response = await _getApiJson(
      user,
      '/DepartmentMaster/findByBranch/${Uri.encodeComponent(id)}',
      const {},
    );
    return _responseRows(response, 'departments');
  }

  Future<List<Map<String, dynamic>>> getActiveCategories({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/CategoryMaster/findActiveCategory',
      const {},
    );
    return _responseRows(response, 'document categories');
  }

  Future<List<Map<String, dynamic>>> getAllCategories({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/CategoryMaster/findAll',
      const {},
    );
    return _responseRows(response, 'document categories');
  }

  Future<List<Map<String, dynamic>>> getActiveYears({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/YearMaster/findActiveYear',
      const {},
    );
    return _responseRows(response, 'active years');
  }

  Future<List<Map<String, dynamic>>> getAllYears({
    required UserModel user,
  }) async {
    final response = await _getApiJson(user, '/YearMaster/findAll', const {});
    return _responseRows(response, 'years');
  }

  Future<List<Map<String, dynamic>>> getDocumentsByDepartmentId({
    required UserModel user,
    required String departmentId,
  }) async {
    final id = int.tryParse(departmentId.trim());
    if (id == null || id <= 0) {
      throw const ApiException(
        'Cannot load department documents without a valid department ID.',
      );
    }
    try {
      final response = await _getApiJson(
        user,
        '/api/documents/findByDepartmrntId/$id',
        const {},
      );
      return _responseRows(response, 'department documents');
    } on ApiException catch (error) {
      if (error.statusCode == 404 &&
          error.message.toLowerCase().contains('no documents found')) {
        return const [];
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getAllBranches({
    required UserModel user,
  }) async {
    final response = await _getApiJson(user, '/branchmaster/findAll', const {});
    return _responseRows(response, 'branches');
  }

  Future<dynamic> searchDocuments({
    required UserModel user,
    required String fileNo,
    required String title,
    required String subject,
    required String version,
    required int? categoryId,
    required int? branchId,
    required int? departmentId,
    required List<Map<String, String>> metadata,
    required int page,
    required int size,
    required int? yearId,
  }) async {
    if (page < 0 || size <= 0) {
      throw const ApiException('Invalid document search page or size.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/documents/search',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'fileNo': fileNo,
              'title': title,
              'subject': subject,
              'version': version,
              'categoryId': categoryId,
              'branchId': branchId,
              'departmentId': departmentId,
              'metadata': metadata,
              'page': page,
              'size': size,
              'yearId': yearId,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not search documents: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not search documents'),
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> getAllDocumentsForCompare({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/api/documents/getAllDocument',
      const {},
    );
    return _responseRows(response, 'documents to compare');
  }

  Future<dynamic> getComparisonFile({
    required UserModel user,
    required String fileIdentifier,
  }) {
    final identifier = fileIdentifier.trim();
    if (identifier.isEmpty) {
      throw const ApiException('Enter a file name or ID to search.');
    }
    return _getApiJson(
      user,
      '/api/documents/getFile/${Uri.encodeComponent(identifier)}',
      const {},
    );
  }

  Future<dynamic> compareDocuments({
    required UserModel user,
    required String firstFileId,
    required String secondFileId,
  }) async {
    final firstId = firstFileId.trim();
    final secondId = secondFileId.trim();
    if (firstId.isEmpty || secondId.isEmpty) {
      throw const ApiException('Select one file on each side to compare.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/documents/compare',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'firstFileId': firstId,
              'secondFileId': secondId,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not compare the selected files: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not compare the files'),
      );
    }
    if (decoded == null) {
      throw const ApiException('The compare endpoint returned no result.');
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> getActiveRoleBranches({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/branchmaster/findActiveRole',
      const {},
    );
    return _responseRows(response, 'active-role branches');
  }

  Future<List<Map<String, dynamic>>> getDocumentsAuditLogs({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/api/documents/getAllDocumentsAuditLog',
      const {},
    );
    return _responseRows(response, 'document audit logs');
  }

  Future<EmployeeReportFile> generateEmployeeReport({
    required UserModel user,
    required String branchId,
    required String departmentId,
    required String startDate,
    required String endDate,
    required String docType,
    String status = '',
  }) async {
    final normalizedType = docType.trim();
    if (normalizedType != 'PDF' && normalizedType != 'Excel') {
      throw const ApiException('Choose PDF or Excel for the report format.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/employee/report/filter',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': '*/*',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'departmentMasterBranchId': int.tryParse(branchId) ?? branchId,
              'departmentMasterId': int.tryParse(departmentId) ?? departmentId,
              'status': status,
              'startDate': startDate,
              'endDate': endDate,
              'docType': normalizedType,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not generate the employee report: $error');
    }

    final contentType = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not generate the employee report'),
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw const ApiException('The employee report is empty.');
    }

    var fileBytes = response.bodyBytes;
    String? fileName;
    final bodyPrefix = latin1
        .decode(
          response.bodyBytes.take(32).toList(growable: false),
          allowInvalid: true,
        )
        .trimLeft();
    final isJsonPayload =
        contentType?.contains('json') == true ||
        bodyPrefix.startsWith('{') ||
        bodyPrefix.startsWith('"');
    if (isJsonPayload) {
      final decoded = _decodeResponse(response);
      final envelope = decoded is Map<String, dynamic> ? decoded : null;
      final payload = envelope?['response'];
      final filePayload = payload is Map<String, dynamic> ? payload : null;
      final fileContent = filePayload?['fileContent'];
      if (fileContent is! String || fileContent.trim().isEmpty) {
        final message = envelope?['message']?.toString();
        throw ApiException(
          message ?? 'The employee report response contained no file content.',
        );
      }

      var encodedContent = fileContent.trim();
      if (encodedContent.startsWith('data:') && encodedContent.contains(',')) {
        encodedContent = encodedContent.substring(
          encodedContent.indexOf(',') + 1,
        );
      }
      try {
        fileBytes = base64.decode(base64.normalize(encodedContent));
      } on FormatException {
        throw const ApiException(
          'The employee report response contained invalid base64 file data.',
        );
      }
      fileName = filePayload?['fileName']?.toString();
    }

    if (fileBytes.isEmpty) {
      throw const ApiException('The employee report is empty.');
    }
    if (normalizedType == 'PDF' &&
        !latin1
            .decode(
              fileBytes.take(1024).toList(growable: false),
              allowInvalid: true,
            )
            .contains('%PDF-')) {
      throw const ApiException(
        'The employee report response did not contain a valid PDF file.',
      );
    }

    final normalizedFileName = fileName?.split(RegExp(r'[/\\]')).last.trim();
    final isPdf = normalizedType == 'PDF';
    final isOpenXmlExcel =
        contentType ==
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ||
        normalizedFileName?.toLowerCase().endsWith('.xlsx') == true;
    final extension = isPdf
        ? 'pdf'
        : isOpenXmlExcel
        ? 'xlsx'
        : 'xls';
    final fallbackMimeType = isPdf
        ? 'application/pdf'
        : isOpenXmlExcel
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        : 'application/vnd.ms-excel';
    final resolvedFileName =
        normalizedFileName == null || normalizedFileName.isEmpty
        ? 'user_report.$extension'
        : normalizedFileName;
    return EmployeeReportFile(
      bytes: fileBytes,
      fileName: resolvedFileName,
      mimeType:
          isJsonPayload ||
              contentType == null ||
              contentType.isEmpty ||
              contentType == 'application/octet-stream'
          ? fallbackMimeType
          : contentType,
    );
  }

  Future<List<Map<String, dynamic>>> searchUploadReports({
    required UserModel user,
    String? branchId,
    String? departmentId,
    String? categoryId,
    String? empId,
    String? fromDate,
    String? toDate,
    List<String>? actionTypes,
  }) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/jasper-report/search',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'branchId': int.tryParse(branchId ?? '') ?? branchId,
              'departmentId': departmentId,
              'categoryId': categoryId,
              'empId': empId,
              'fromDate': fromDate,
              'toDate': toDate,
              'actionTypes': actionTypes,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not search upload reports: $error');
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not search upload reports'),
      );
    }
    return _responseRows(decoded, 'upload reports');
  }

  Future<EmployeeReportFile> generateUploadedFilesReport({
    required UserModel user,
    required String flag,
    String? branchId,
    String? departmentId,
    String? categoryId,
  }) => _generateJasperActionFilesReport(
    user: user,
    actionType: 'UPLOAD',
    flag: flag,
    branchId: branchId,
    departmentId: departmentId,
    categoryId: categoryId,
  );

  Future<EmployeeReportFile> exportUploadedDocuments({
    required UserModel user,
    required String docType,
    String? branchId,
    String? departmentId,
    String? startDate,
    String? endDate,
  }) async {
    final normalizedType = docType.trim().toUpperCase();
    if (!const {'PDF', 'EXCEL'}.contains(normalizedType)) {
      throw const ApiException('Choose PDF or Excel for the report format.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/documents/export/ById',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': '*/*, application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'branchId': int.tryParse(branchId ?? '') ?? branchId,
              'departmentId': int.tryParse(departmentId ?? '') ?? departmentId,
              'employeeId': user.id.toString(),
              'startDate': startDate,
              'endDate': endDate,
              'docType': normalizedType,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not export uploaded documents: $error');
    }

    final contentType = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not export uploaded documents'),
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw const ApiException('The uploaded document report is empty.');
    }

    var fileBytes = response.bodyBytes;
    var fileName = _reportFileNameFromHeader(
      response.headers['content-disposition'],
    );
    final bodyPrefix = latin1
        .decode(
          response.bodyBytes.take(32).toList(growable: false),
          allowInvalid: true,
        )
        .trimLeft();
    final isJsonPayload =
        contentType?.contains('json') == true ||
        bodyPrefix.startsWith('{') ||
        bodyPrefix.startsWith('"');
    if (isJsonPayload) {
      final decoded = _decodeResponse(response);
      final envelope = decoded is Map<String, dynamic> ? decoded : null;
      final payload = envelope?['response'];
      final filePayload = payload is Map<String, dynamic> ? payload : null;
      final fileContent = filePayload?['fileContent'];
      if (fileContent is! String || fileContent.trim().isEmpty) {
        final message = envelope?['message']?.toString();
        throw ApiException(
          message ?? 'The uploaded document response contained no file data.',
        );
      }

      var encodedContent = fileContent.trim();
      if (encodedContent.startsWith('data:') && encodedContent.contains(',')) {
        encodedContent = encodedContent.substring(
          encodedContent.indexOf(',') + 1,
        );
      }
      try {
        fileBytes = base64.decode(base64.normalize(encodedContent));
      } on FormatException {
        throw const ApiException(
          'The uploaded document response contained invalid base64 file data.',
        );
      }
      fileName = filePayload?['fileName']?.toString() ?? fileName;
    }

    if (fileBytes.isEmpty) {
      throw const ApiException('The uploaded document report is empty.');
    }

    final isExcel = normalizedType == 'EXCEL';
    final isOpenXmlExcel =
        contentType ==
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ||
        fileName?.toLowerCase().endsWith('.xlsx') == true ||
        (fileBytes.length >= 2 && fileBytes[0] == 0x50 && fileBytes[1] == 0x4b);
    if (!isExcel &&
        !latin1
            .decode(
              fileBytes.take(1024).toList(growable: false),
              allowInvalid: true,
            )
            .contains('%PDF-')) {
      throw const ApiException(
        'The uploaded document response did not contain a valid PDF file.',
      );
    }

    final extension = isExcel
        ? isOpenXmlExcel
              ? 'xlsx'
              : 'xls'
        : 'pdf';
    final normalizedFileName = fileName?.split(RegExp(r'[/\\]')).last.trim();
    final resolvedFileName =
        normalizedFileName == null || normalizedFileName.isEmpty
        ? 'uploaded_documents.$extension'
        : normalizedFileName;
    final fallbackMimeType = isExcel
        ? isOpenXmlExcel
              ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
              : 'application/vnd.ms-excel'
        : 'application/pdf';
    return EmployeeReportFile(
      bytes: fileBytes,
      fileName: resolvedFileName,
      mimeType:
          isJsonPayload ||
              contentType == null ||
              contentType.isEmpty ||
              contentType == 'application/octet-stream'
          ? fallbackMimeType
          : contentType,
    );
  }

  Future<EmployeeReportFile> generateArchivedFilesReport({
    required UserModel user,
    required String flag,
    String? branchId,
    String? departmentId,
    String? categoryId,
  }) => _generateJasperActionFilesReport(
    user: user,
    actionType: 'ARCHIVE',
    flag: flag,
    branchId: branchId,
    departmentId: departmentId,
    categoryId: categoryId,
  );

  Future<EmployeeReportFile> _generateJasperActionFilesReport({
    required UserModel user,
    required String actionType,
    required String flag,
    String? branchId,
    String? departmentId,
    String? categoryId,
  }) async {
    final normalizedActionType = actionType.trim().toUpperCase();
    final resourceName = switch (normalizedActionType) {
      'UPLOAD' => 'uploaded-files',
      'ARCHIVE' => 'archived-files',
      _ => throw const ApiException('Unsupported Jasper report action.'),
    };
    final normalizedFlag = flag.trim().toUpperCase();
    if (!const {'D', 'P', 'E'}.contains(normalizedFlag)) {
      throw const ApiException('Choose a valid Jasper report action.');
    }

    final uri =
        Uri.parse(
          '${AppConstants.apiBaseUrl}/jasper-report/$resourceName',
        ).replace(
          queryParameters: {
            'branchId': branchId ?? '0',
            'departmentId': departmentId ?? '0',
            'employeeId': '0',
            'categoryId': categoryId ?? '0',
            'actionType': normalizedActionType,
            'flag': normalizedFlag,
            'deviceId': AppConstants.deviceId,
          },
        );
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': '*/*',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not generate the $resourceName report: $error');
    }

    final contentType = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not generate the $resourceName report'),
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw ApiException('The $resourceName report is empty.');
    }

    var fileBytes = response.bodyBytes;
    var fileName = _reportFileNameFromHeader(
      response.headers['content-disposition'],
    );
    final bodyPrefix = latin1
        .decode(
          response.bodyBytes.take(32).toList(growable: false),
          allowInvalid: true,
        )
        .trimLeft();
    final isJsonPayload =
        contentType?.contains('json') == true ||
        bodyPrefix.startsWith('{') ||
        bodyPrefix.startsWith('"');
    if (isJsonPayload) {
      final decoded = _decodeResponse(response);
      final envelope = decoded is Map<String, dynamic> ? decoded : null;
      final payload = envelope?['response'];
      final filePayload = payload is Map<String, dynamic> ? payload : null;
      final fileContent = filePayload?['fileContent'];
      if (fileContent is! String || fileContent.trim().isEmpty) {
        final message = envelope?['message']?.toString();
        throw ApiException(
          message ?? 'The $resourceName response contained no file content.',
        );
      }

      var encodedContent = fileContent.trim();
      if (encodedContent.startsWith('data:') && encodedContent.contains(',')) {
        encodedContent = encodedContent.substring(
          encodedContent.indexOf(',') + 1,
        );
      }
      try {
        fileBytes = base64.decode(base64.normalize(encodedContent));
      } on FormatException {
        throw const ApiException(
          'The Jasper report response contained invalid base64 file data.',
        );
      }
      fileName = filePayload?['fileName']?.toString() ?? fileName;
    }

    if (fileBytes.isEmpty) {
      throw ApiException('The $resourceName report is empty.');
    }

    final isExcel = normalizedFlag == 'E';
    final isOpenXmlExcel =
        contentType ==
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ||
        fileName?.toLowerCase().endsWith('.xlsx') == true;
    if (!isExcel &&
        !latin1
            .decode(
              fileBytes.take(1024).toList(growable: false),
              allowInvalid: true,
            )
            .contains('%PDF-')) {
      throw const ApiException(
        'The Jasper report response did not contain a valid PDF file.',
      );
    }

    final extension = isExcel
        ? isOpenXmlExcel
              ? 'xlsx'
              : 'xls'
        : 'pdf';
    final normalizedFileName = fileName?.split(RegExp(r'[/\\]')).last.trim();
    final resolvedFileName =
        normalizedFileName == null || normalizedFileName.isEmpty
        ? '${normalizedActionType.toLowerCase()}_files.$extension'
        : normalizedFileName;
    final fallbackMimeType = isExcel
        ? isOpenXmlExcel
              ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
              : 'application/vnd.ms-excel'
        : 'application/pdf';
    return EmployeeReportFile(
      bytes: fileBytes,
      fileName: resolvedFileName,
      mimeType:
          isJsonPayload ||
              contentType == null ||
              contentType.isEmpty ||
              contentType == 'application/octet-stream'
          ? fallbackMimeType
          : contentType,
    );
  }

  String? _reportFileNameFromHeader(String? contentDisposition) {
    if (contentDisposition == null) return null;
    final match = RegExp(
      r"""filename\*?=(?:UTF-8'')?["]?([^";]+)""",
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    final fileName = match?.group(1)?.trim();
    if (fileName == null || fileName.isEmpty) return null;
    try {
      return Uri.decodeComponent(fileName);
    } on FormatException {
      return fileName;
    }
  }

  Future<List<Map<String, dynamic>>> uploadDocumentFiles({
    required UserModel user,
    required String category,
    required String year,
    required String version,
    required String branch,
    required String department,
    required List<({String name, Uint8List bytes})> files,
  }) async {
    if (files.isEmpty) {
      throw const ApiException('Select at least one file to upload.');
    }
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/documents/upload',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll({
        'Accept': 'application/json',
        'Authorization': _authorizationHeader(user),
        'deviceId': AppConstants.deviceId,
      })
      ..fields.addAll({
        'category': category,
        'year': year,
        'version': version,
        'branch': branch,
        'department': department,
      });
    for (final file in files) {
      request.files.add(
        http.MultipartFile.fromBytes('files', file.bytes, filename: file.name),
      );
    }
    late final http.StreamedResponse streamed;
    try {
      streamed = await request.send().timeout(const Duration(seconds: 60));
    } on Exception catch (error) {
      throw ApiException('Could not upload document files: $error');
    }
    final response = await http.Response.fromStream(streamed);
    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(message ?? _responseError(response, 'Upload failed'));
    }
    final payload = decoded is Map<String, dynamic>
        ? decoded['response'] ?? decoded
        : decoded;
    if (payload is Map<String, dynamic>) {
      final errors = payload['errors'];
      if (errors is List && errors.isNotEmpty) {
        final messages = errors.map((error) => error.toString()).join('; ');
        throw ApiException('File upload failed: $messages');
      }
    }
    final rows = payload is Map<String, dynamic>
        ? payload['uploadedFiles']
        : null;
    if (rows is! List) {
      throw const ApiException('The upload response contained no files.');
    }
    final uploadedFiles = rows.whereType<Map<String, dynamic>>().toList(
      growable: false,
    );
    if (uploadedFiles.length != files.length ||
        uploadedFiles.any(
          (file) => file['path'] is! String || (file['path'] as String).isEmpty,
        )) {
      throw const ApiException(
        'The server did not confirm that all selected files were uploaded.',
      );
    }
    return uploadedFiles;
  }

  Future<Map<String, dynamic>> saveDocument({
    required UserModel user,
    required Map<String, dynamic> documentHeader,
    required List<Map<String, dynamic>> filePaths,
    List<Map<String, dynamic>> metadata = const [],
  }) async {
    if (filePaths.isEmpty ||
        filePaths.any(
          (file) => file['path'] is! String || (file['path'] as String).isEmpty,
        )) {
      throw const ApiException(
        'Cannot save the document until the server returns a file path for every uploaded file.',
      );
    }
    return _postDocumentMutation(
      user: user,
      path: '/api/documents/save',
      method: 'POST',
      body: {
        'documentHeader': documentHeader,
        'filePaths': filePaths,
        'metadata': metadata,
        'archive': false,
      },
    );
  }

  Future<Map<String, dynamic>> getNextDocumentVersion({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final id = int.tryParse(documentHeaderId.trim());
    if (id == null) {
      throw const ApiException(
        'Cannot load a next version without a valid ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/api/documents/next-version/$id/${user.id}',
      const {},
    );
    if (response is Map<String, dynamic>) {
      final payload = response['response'];
      if (payload is Map<String, dynamic>) return payload;
      return response;
    }
    throw const ApiException('Invalid next-version response.');
  }

  Future<void> updateDocument({
    required UserModel user,
    required Map<String, dynamic> payload,
  }) async {
    await _postDocumentMutation(
      user: user,
      path: '/api/documents/update',
      method: 'PUT',
      body: payload,
    );
  }

  Future<Map<String, dynamic>> _postDocumentMutation({
    required UserModel user,
    required String path,
    required String method,
    required Map<String, dynamic> body,
  }) async {
    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}$path',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': _authorizationHeader(user),
        'deviceId': AppConstants.deviceId,
      };
      response = method == 'PUT'
          ? await _client
                .put(uri, headers: headers, body: jsonEncode(body))
                .timeout(const Duration(seconds: 30))
          : await _client
                .post(uri, headers: headers, body: jsonEncode(body))
                .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not save the document: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _decodeResponse(response);
      String? message;
      if (decoded is Map<String, dynamic>) {
        message =
            decoded['message']?.toString() ??
            decoded['error']?.toString() ??
            (decoded['response'] is Map<String, dynamic>
                ? (decoded['response'] as Map<String, dynamic>)['message']
                      ?.toString()
                : null);
      }
      final bodyText = response.body.trim();
      if (message == null &&
          bodyText.isNotEmpty &&
          bodyText != '{}' &&
          bodyText.length < 1000) {
        message = bodyText;
      }
      throw ApiException(
        message ?? _responseError(response, 'Could not save the document'),
      );
    }
    final decoded = _decodeResponse(response);
    if (decoded is Map<String, dynamic>) {
      final payload = decoded['response'];
      final result = payload is Map<String, dynamic> ? payload : decoded;
      final success = result['success'];
      if (success == false || success?.toString().toLowerCase() == 'false') {
        throw ApiException(
          result['message']?.toString() ??
              result['error']?.toString() ??
              'The server rejected the document save.',
        );
      }
      final errors = result['errors'];
      if (errors is List && errors.isNotEmpty) {
        throw ApiException(
          'The server rejected the document save: ${errors.join('; ')}',
        );
      }
      if (payload is Map<String, dynamic>) return payload;
      return decoded;
    }
    return const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getPendingEmployeesByBranch({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/employee/pending-by-branch',
      const {},
    );
    return _responseRows(response, 'pending employees');
  }

  Future<List<Map<String, dynamic>>> getActiveEmployeeRoles({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/RoleMaster/findActiveRole',
      const {},
    );
    return _responseRows(response, 'active employee roles');
  }

  Future<void> updateEmployeeRole({
    required UserModel user,
    required String employeeId,
    required int roleId,
  }) async {
    final id = int.tryParse(employeeId.trim());
    if (id == null || id <= 0) {
      throw const ApiException(
        'Cannot assign a role without a valid employee ID.',
      );
    }
    if (roleId <= 0) {
      throw const ApiException('Select a valid role to assign.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/employee/$id/role',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({'roleId': roleId.toString()}),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not assign the employee role: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not assign the employee role'),
      );
    }
  }

  Future<List<DocumentModel>> getPendingDocuments({
    required UserModel user,
    String? branchId,
    String? departmentId,
  }) async {
    late final String path;
    if (user.role == UserRole.user) {
      path = '/api/documents/pending/employee/${user.id}';
    } else if (branchId == null && departmentId == null) {
      path = '/api/documents/pendingByBranch/1/1';
    } else {
      final normalizedBranchId = branchId?.trim();
      final normalizedDepartmentId = departmentId?.trim();
      if (normalizedBranchId == null ||
          normalizedBranchId.isEmpty ||
          normalizedDepartmentId == null ||
          normalizedDepartmentId.isEmpty) {
        throw const ApiException(
          'A branch and department are required to load pending documents.',
        );
      }
      path =
          '/api/documents/pendingByBranch/'
          '${Uri.encodeComponent(normalizedBranchId)}/'
          '${Uri.encodeComponent(normalizedDepartmentId)}';
    }
    final response = await _getApiJson(user, path, const {});
    return _responseRows(
      response,
      'pending documents',
    ).map(DocumentModel.fromPendingJson).toList(growable: false);
  }

  Future<List<DocumentModel>> getApprovedDocuments({
    required UserModel user,
  }) async {
    if (user.role == UserRole.user) {
      final response = await _getApiJson(
        user,
        '/api/documents/approved/employee/${user.id}',
        const {},
      );
      return _responseRows(response, 'approved documents')
          .map(
            (json) => DocumentModel.fromPendingJson(
              json,
            ).withStatus(DocumentStatus.approved),
          )
          .toList(growable: false);
    }
    final response = await _getApiJson(
      user,
      '/api/documents/approvedByEmp',
      const {},
      requestHeaders: {'employeeId': user.id.toString()},
    );
    return _responseRows(response, 'approved documents')
        .map((json) {
          return DocumentModel.fromPendingJson(
            json,
          ).withStatus(DocumentStatus.approved);
        })
        .toList(growable: false);
  }

  Future<List<DocumentModel>> getRejectedDocuments({
    required UserModel user,
  }) async {
    final response = user.role == UserRole.user
        ? await _getApiJson(
            user,
            '/api/documents/rejected/employee/${user.id}',
            const {},
          )
        : await _getApiJson(
            user,
            '/api/documents/rejectedByEmp',
            const {},
            requestHeaders: {'employeeId': user.id.toString()},
          );
    return _responseRows(response, 'rejected documents')
        .map((json) {
          return DocumentModel.fromPendingJson(
            json,
          ).withStatus(DocumentStatus.rejected);
        })
        .toList(growable: false);
  }

  Future<List<DocumentModel>> getTrashDocuments({
    required UserModel user,
  }) async {
    final response = user.role == UserRole.user
        ? await _getApiJson(
            user,
            '/api/documents/approved/employee/${user.id}',
            const {},
          )
        : await _getApiJson(
            user,
            '/api/documents/approvedTrashByEmp',
            const {},
            requestHeaders: {'employeeId': user.id.toString()},
          );
    return _responseRows(response, 'trash documents')
        .map((json) {
          return DocumentModel.fromPendingJson(
            json,
          ).withStatus(DocumentStatus.trash);
        })
        .toList(growable: false);
  }

  Future<void> setDocumentTrashStatus({
    required UserModel user,
    required String documentDetailId,
    required bool isDeleted,
  }) async {
    final id = int.tryParse(documentDetailId.trim());
    if (id == null || id <= 0) {
      throw const ApiException(
        'Cannot update trash status without a valid document header ID.',
      );
    }

    final uri =
        Uri.parse(
          '${AppConstants.apiBaseUrl}/api/documents/delete-status/$id',
        ).replace(
          queryParameters: {
            'isDeleted': isDeleted.toString(),
            'deviceId': AppConstants.deviceId,
          },
        );
    final authorization = _authorizationHeader(user);
    late final http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Authorization': authorization,
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not update document trash status: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not update document trash status'),
        statusCode: response.statusCode,
      );
    }
  }

  Future<void> setDocumentTrashStatusForDocument({
    required UserModel user,
    required String documentHeaderId,
    required List<int> documentDetailIds,
    required bool isDeleted,
  }) async {
    final details = documentDetailIds.isNotEmpty
        ? documentDetailIds
        : (await getAllDocumentDetails(
            user: user,
            documentHeaderId: documentHeaderId,
          )).documentDetailIds;
    if (details.isEmpty) {
      throw const ApiException(
        'The document details did not include IDs, so its trash status could not be updated.',
      );
    }

    for (final id in details) {
      await setDocumentTrashStatus(
        user: user,
        documentDetailId: '$id',
        isDeleted: isDeleted,
      );
    }
  }

  Future<List<DocumentModel>> getDuplicateDocuments({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/api/documents/duplicates',
      const {},
    );
    return _responseRows(
      response,
      'duplicate documents',
    ).map(DocumentModel.fromPendingJson).toList(growable: false);
  }

  Future<List<DocumentModel>> getDocumentsSharedWithMe({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/document-share/shared-with-me',
      const {},
    );
    return _responseRows(response, 'shared documents')
        .map(
          (json) => DocumentModel.fromPendingJson(
            json,
          ).withStatus(DocumentStatus.shared),
        )
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getDocumentShares({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final headerId = int.tryParse(documentHeaderId.trim());
    if (headerId == null) {
      throw const ApiException(
        'Cannot load shares without a valid document header ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/document-share/document/$headerId/shares',
      const {},
    );
    return _responseRows(response, 'document shares');
  }

  Future<List<Map<String, dynamic>>> getCurrentBranchDepartmentEmployees({
    required UserModel user,
  }) async {
    final response = await _getApiJson(
      user,
      '/employee/current/branch-department',
      const {},
    );
    return _responseRows(response, 'branch and department employees');
  }

  Future<void> shareDocument({
    required UserModel user,
    required String documentHeaderId,
    required List<int> documentDetailIds,
    required List<int> recipientIds,
    String? endTime,
  }) async {
    final headerId = int.tryParse(documentHeaderId.trim());
    if (headerId == null || headerId <= 0) {
      throw const ApiException(
        'Cannot share a document without a valid document header ID.',
      );
    }
    if (documentDetailIds.isEmpty || documentDetailIds.any((id) => id <= 0)) {
      throw const ApiException(
        'Select a document with valid attached file details to share.',
      );
    }
    if (recipientIds.isEmpty || recipientIds.any((id) => id <= 0)) {
      throw const ApiException('Select at least one valid recipient.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/document-share/share',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Content-Type': 'application/json',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
            body: jsonEncode({
              'documentHeaderId': headerId,
              'documentDetailIds': documentDetailIds,
              'recipientIds': recipientIds,
              'endTime': endTime,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not share the document: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _decodeResponse(response);
      String? serverMessage;
      if (decoded is Map<String, dynamic>) {
        final result = decoded['response'];
        if (result is Map<String, dynamic>) {
          for (final key in const ['message', 'status', 'error']) {
            final value = result[key];
            if (value is String && value.trim().isNotEmpty) {
              serverMessage = value.trim();
              break;
            }
          }
        } else if (result is String && result.trim().isNotEmpty) {
          serverMessage = result.trim();
        }
        final topLevelMessage = decoded['message'] ?? decoded['error'];
        if (serverMessage == null &&
            topLevelMessage is String &&
            topLevelMessage.trim().isNotEmpty) {
          serverMessage = topLevelMessage.trim();
        }
      }
      throw ApiException(
        serverMessage == null
            ? _responseError(response, 'Could not share the document')
            : 'Could not share the document: $serverMessage',
        statusCode: response.statusCode,
      );
    }
  }

  Future<void> updateDocumentApprovalStatus({
    required UserModel user,
    required String documentId,
    required String status,
    String? rejectionReason,
  }) async {
    final id = int.tryParse(documentId.trim());
    if (id == null) {
      throw const ApiException(
        'Cannot update approval without a valid document ID.',
      );
    }
    final normalizedStatus = status.trim().toUpperCase();
    if (normalizedStatus != 'APPROVED' && normalizedStatus != 'REJECTED') {
      throw const ApiException('Choose APPROVED or REJECTED.');
    }
    final normalizedReason = rejectionReason?.trim();
    if (normalizedStatus == 'REJECTED' &&
        (normalizedReason == null || normalizedReason.isEmpty)) {
      throw const ApiException('Enter a reason before rejecting the file.');
    }

    final uri =
        Uri.parse(
          '${AppConstants.apiBaseUrl}/api/documents/$id/approval-status',
        ).replace(
          queryParameters: {
            'status': normalizedStatus,
            if (normalizedStatus == 'REJECTED')
              'rejectionReason': normalizedReason!,
            'deviceId': AppConstants.deviceId,
          },
        );
    late final http.Response response;
    try {
      response = await _client
          .patch(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not update document approval status: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not update document approval status'),
      );
    }
  }

  Future<PendingDocumentDetail> getPendingDocumentDetails({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final headerId = int.tryParse(documentHeaderId.trim());
    if (headerId == null) {
      throw const ApiException(
        'Cannot load document details without a numeric document header ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/api/documents/byDocumentHeader/$headerId/PENDING',
      const {},
    );
    try {
      return PendingDocumentDetail.fromJson(response);
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<PendingDocumentDetail> getRejectedDocumentDetails({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final headerId = int.tryParse(documentHeaderId.trim());
    if (headerId == null) {
      throw const ApiException(
        'Cannot load document details without a numeric document header ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/api/documents/byDocumentHeader/$headerId/REJECTED',
      const {},
    );
    try {
      return PendingDocumentDetail.fromJson(response);
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<PendingDocumentDetail> getAllDocumentDetails({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final headerId = int.tryParse(documentHeaderId.trim());
    if (headerId == null || headerId <= 0) {
      throw const ApiException(
        'Cannot load document details without a numeric document header ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/api/documents/byDocumentHeader/$headerId/ALL',
      const {},
    );
    try {
      return PendingDocumentDetail.fromJson(response);
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<Map<String, dynamic>> readQrCode({
    required UserModel user,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      throw const ApiException('The QR image is empty.');
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/documents/read',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll({
        'Accept': 'application/json',
        'Authorization': _authorizationHeader(user),
        'deviceId': AppConstants.deviceId,
      })
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: fileName),
      );
    late final http.StreamedResponse streamed;
    try {
      streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not read the QR image: $error');
    }
    final response = await http.Response.fromStream(streamed);
    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not read the QR image'),
      );
    }
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw ApiException('The QR image response did not contain a document ID.');
  }

  Future<PendingDocumentDetail> findDocumentById({
    required UserModel user,
    required String documentId,
  }) async {
    final id = int.tryParse(documentId.trim());
    if (id == null || id <= 0) {
      throw const ApiException('Enter a valid document ID from the QR code.');
    }
    final response = await _getApiJson(
      user,
      '/api/documents/findBy/$id',
      const {},
    );
    try {
      return PendingDocumentDetail.fromJson(response);
    } on FormatException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<PendingDocumentDetail> findDocumentByDetailsId({
    required UserModel user,
    required String detailsId,
  }) async {
    final id = int.tryParse(detailsId.trim());
    if (id == null || id <= 0) {
      throw const ApiException(
        'Cannot load OCR result details without a valid details ID.',
      );
    }
    final response = await _getApiJson(
      user,
      '/api/documents/findByDetailsId/$id',
      const {},
    );
    try {
      return PendingDocumentDetail.fromJson(response);
    } on FormatException catch (error) {
      throw ApiException(
        'Could not read OCR document details: ${error.message}',
      );
    }
  }

  Future<Map<String, dynamic>> getDocumentHeaderById({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final id = int.tryParse(documentHeaderId.trim());
    if (id == null || id <= 0) {
      throw const ApiException('Enter a valid document header ID.');
    }
    final response = await _getApiJson(
      user,
      '/api/documents/findBy/$id',
      const {},
    );
    if (response is! Map<String, dynamic>) {
      throw const ApiException('Invalid document details response.');
    }
    final payload = response['response'];
    if (payload is Map<String, dynamic>) {
      final header = payload['documentHeader'];
      if (header is Map<String, dynamic>) {
        return {...payload, ...header}..remove('documentHeader');
      }
      return payload;
    }
    final header = response['documentHeader'];
    if (header is Map<String, dynamic>) {
      return {...response, ...header}..remove('documentHeader');
    }
    return response;
  }

  Future<Uint8List> getPendingDocumentQrCode({
    required UserModel user,
    required String documentHeaderId,
  }) => getDocumentQrCode(user: user, documentHeaderId: documentHeaderId);

  Future<Uint8List> getDocumentQrCode({
    required UserModel user,
    required String documentHeaderId,
  }) async {
    final headerId = int.tryParse(documentHeaderId.trim());
    if (headerId == null) {
      throw const ApiException(
        'Cannot load the QR code without a numeric document header ID.',
      );
    }

    final uri = Uri.parse(
      '${AppConstants.apiBaseUrl}/api/documents/documents/download/qr/$headerId',
    ).replace(queryParameters: {'deviceId': AppConstants.deviceId});
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'image/png, application/octet-stream',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not load the document QR code: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not load the document QR code'),
      );
    }
    final bytes = response.bodyBytes;
    if (bytes.length < 8 ||
        bytes[0] != 0x89 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x4e ||
        bytes[3] != 0x47 ||
        bytes[4] != 0x0d ||
        bytes[5] != 0x0a ||
        bytes[6] != 0x1a ||
        bytes[7] != 0x0a) {
      throw const ApiException(
        'The document QR endpoint did not return a valid PNG image.',
      );
    }
    return bytes;
  }

  Future<Uint8List> getDocumentAttachment({
    required UserModel user,
    required String filePath,
    String action = 'view',
  }) async {
    if (action != 'view' && action != 'download') {
      throw const ApiException('Unsupported document attachment action.');
    }
    final normalizedPath = filePath.trim().replaceAll('\\', '/');
    final parsedPath = Uri.tryParse(normalizedPath);
    final suppliedSegments =
        parsedPath?.pathSegments ?? normalizedPath.split('/');
    final nonEmptySegments = suppliedSegments
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    var downloadPathStart = -1;
    for (var index = 0; index + 2 < nonEmptySegments.length; index++) {
      if (nonEmptySegments[index].toLowerCase() == 'api' &&
          nonEmptySegments[index + 1].toLowerCase() == 'documents' &&
          nonEmptySegments[index + 2].toLowerCase() == 'download') {
        downloadPathStart = index + 3;
        break;
      }
    }
    final pathSegments = downloadPathStart < 0
        ? nonEmptySegments
        : nonEmptySegments.skip(downloadPathStart).toList(growable: false);
    if (pathSegments.isEmpty) {
      throw const ApiException(
        'Cannot view an attachment without a file path.',
      );
    }

    final baseUri = Uri.parse(AppConstants.apiBaseUrl);
    final uri = Uri(
      scheme: baseUri.scheme,
      host: baseUri.host,
      port: baseUri.hasPort ? baseUri.port : null,
      pathSegments: [
        ...baseUri.pathSegments.where((segment) => segment.isNotEmpty),
        'api',
        'documents',
        'download',
        ...pathSegments,
      ],
      queryParameters: {'action': action, 'deviceId': AppConstants.deviceId},
    );
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': '*/*',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
            },
          )
          .timeout(const Duration(seconds: 30));
    } on Exception catch (error) {
      throw ApiException('Could not load the document attachment: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not load the document attachment'),
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw const ApiException('The document attachment is empty.');
    }
    return response.bodyBytes;
  }

  Future<String> translateText({
    required String text,
    required String targetLanguage,
    String sourceLanguage = 'en',
  }) async {
    final uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': text,
      'langpair': '$sourceLanguage|$targetLanguage',
    });
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not translate text: $error');
    }
    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_responseError(response, 'Translation failed'));
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['responseData'] is! Map<String, dynamic>) {
      throw ApiException(
        _responseError(response, 'Invalid translation response'),
      );
    }
    final translated =
        (decoded['responseData'] as Map<String, dynamic>)['translatedText'];
    if (translated is! String || translated.isEmpty) {
      throw const ApiException(
        'Translation response contained no translated text.',
      );
    }
    await saveFallbackTranslation(
      sourceText: text,
      translatedText: translated,
      languageCode: targetLanguage,
    );
    return translated;
  }

  Future<void> saveFallbackTranslation({
    required String sourceText,
    required String translatedText,
    required String languageCode,
  }) async {
    final uri = Uri.parse('${AppConstants.apiBaseUrl}/translate/saveFallback');
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'sourceText': sourceText,
              'translatedText': translatedText,
              'languageCode': languageCode,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not save fallback translation: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _responseError(response, 'Could not save fallback translation'),
      );
    }
  }

  String _authorizationHeader(UserModel user) {
    final token = user.token.trim();
    if (token.isEmpty) {
      throw const ApiException(
        'Your session has expired. Please sign in again.',
      );
    }
    return token.toLowerCase().startsWith('bearer ') ? token : 'Bearer $token';
  }

  Future<dynamic> _getApiJson(
    UserModel user,
    String path,
    Map<String, String> queryParameters, {
    Map<String, String> requestHeaders = const {},
  }) async {
    final uri = Uri.parse('${AppConstants.apiBaseUrl}$path').replace(
      queryParameters: {...queryParameters, 'deviceId': AppConstants.deviceId},
    );
    late final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/json, application/xml, text/xml',
              'Authorization': _authorizationHeader(user),
              'deviceId': AppConstants.deviceId,
              ...requestHeaders,
            },
          )
          .timeout(const Duration(seconds: 20));
    } on Exception catch (error) {
      throw ApiException('Could not load $path: $error');
    }
    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']?.toString()
          : null;
      throw ApiException(
        message ?? _responseError(response, 'Could not load $path'),
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  GraphData _monthlyGraph(Map<String, dynamic> response, int year) {
    final months = _stringList(response['months']);
    final series =
        [
              ('Rejected', 'rejectedDocuments', 0xFFE53935),
              ('Approved', 'approvedDocuments', 0xFF16A34A),
              ('Pending', 'pendingDocuments', 0xFFF59E0B),
            ]
            .map((entry) {
              final values = _numberList(response[entry.$2]);
              if (months.length != values.length) {
                throw const ApiException(
                  'Monthly documents response has mismatched month and count data.',
                );
              }
              return GraphSeries(
                name: entry.$1,
                values: values,
                color: entry.$3,
              );
            })
            .toList(growable: false);
    return GraphData(
      title: 'Monthly documents',
      labels: months,
      series: series,
      chartType: GraphChartType.bar,
      year: year,
    );
  }

  GraphData _fileTypeGraph(dynamic response, int year) {
    if (response is! List) {
      throw const ApiException('Invalid top file types response.');
    }
    final rows = _objectRows(response)
        .where((row) => int.tryParse('${row['year']}') == year)
        .toList(growable: false);
    return GraphData(
      title: 'Top file types, $year',
      labels: rows.map((row) => row['fileType']?.toString() ?? '').toList(),
      values: rows.map((row) => _number(row['fileCount']).toDouble()).toList(),
      chartType: GraphChartType.radar,
      year: year,
    );
  }

  GraphData _topBranchesGraph(Map<String, dynamic> response, int year) {
    final branches = _stringList(response['branches']);
    final approved = _numberList(response['approvedDocuments']);
    final pending = _numberList(response['pendingDocuments']);
    final rejected = _numberList(response['rejectedDocuments']);
    if (branches.length != approved.length ||
        branches.length != pending.length ||
        branches.length != rejected.length) {
      throw const ApiException(
        'Top branches response has mismatched branch and count data.',
      );
    }
    return GraphData(
      title: 'Top branch documents, $year',
      labels: branches,
      chartType: GraphChartType.line,
      year: year,
      series: [
        GraphSeries(name: 'Rejected', values: rejected, color: 0xFFE53935),
        GraphSeries(name: 'Approved', values: approved, color: 0xFF16A34A),
        GraphSeries(name: 'Pending', values: pending, color: 0xFFF59E0B),
      ],
    );
  }

  GraphData _employeeStatusGraph(List<Map<String, dynamic>> rows, int year) {
    final matchingRows = rows.where(
      (row) => int.tryParse('${row['year']}') == year,
    );
    final row = matchingRows.firstOrNull;
    if (row == null) {
      return GraphData(
        title: 'Users Status, $year',
        labels: const [],
        values: const [],
        chartType: GraphChartType.doughnut,
        unit: 'Users',
        year: year,
      );
    }
    return GraphData(
      title: 'Users Status, $year',
      labels: const ['Active', 'Inactive', 'Pending'],
      values: [
        _number(row['activeCount']).toDouble(),
        _number(row['inactiveCount']).toDouble(),
        _number(row['pendingCount']).toDouble(),
      ],
      chartType: GraphChartType.doughnut,
      unit: 'Users',
      year: year,
    );
  }

  List<Map<String, dynamic>> _objectRows(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  List<Map<String, dynamic>> _responseRows(dynamic value, String resource) {
    if (value is List) {
      if (value.any((item) => item is! Map<String, dynamic>)) {
        throw ApiException('Invalid $resource response.');
      }
      return value.cast<Map<String, dynamic>>().toList(growable: false);
    }
    if (value is Map<String, dynamic>) {
      for (final key in const ['response', 'data', 'content', 'items']) {
        if (value.containsKey(key)) {
          return _responseRows(value[key], resource);
        }
      }
    }
    throw ApiException('Invalid $resource response.');
  }

  List<String> _stringList(dynamic value) {
    if (value is! List) throw const ApiException('Invalid chart labels.');
    return value.map((item) => item.toString()).toList(growable: false);
  }

  List<double> _numberList(dynamic value) {
    if (value is! List) throw const ApiException('Invalid chart counts.');
    return value
        .map((item) => _number(item).toDouble())
        .toList(growable: false);
  }

  int _number(dynamic value) {
    if (value is num) return value.round();
    final parsed = int.tryParse('$value');
    if (parsed == null) {
      throw const ApiException('Invalid numeric chart value.');
    }
    return parsed;
  }

  String _dateTime(int year, int month, int day, String time) =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')} $time';

  String _apiRoleName(UserRole role) => switch (role) {
    UserRole.systemAdmin => 'ADMIN',
    UserRole.branchAdmin => 'BRANCH ADMIN',
    UserRole.departmentAdmin => 'DEPARTMENT ADMIN',
    UserRole.user => 'USER',
  };

  dynamic _decodeResponse(http.Response response) {
    var body = response.body;
    if (body.startsWith('\uFEFF')) {
      body = body.substring(1);
    }

    try {
      var decoded = jsonDecode(body);
      if (decoded is String) {
        try {
          decoded = jsonDecode(decoded);
        } on FormatException {
          // Plain-text responses will be surfaced with status and body details.
        }
      }
      return decoded;
    } on FormatException {
      try {
        return _decodeXml(body);
      } on XmlException {
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return null;
        }
        throw ApiException(_responseError(response, 'Invalid login response'));
      }
    }
  }

  Map<String, dynamic> _decodeXml(String body) {
    final document = XmlDocument.parse(body);
    final values = <String, dynamic>{};
    for (final element
        in document.rootElement.descendants.whereType<XmlElement>()) {
      if (element.childElements.isNotEmpty) continue;
      values[element.name.local] = element.innerText.trim();
    }

    return values;
  }

  String _responseError(http.Response response, String prefix) {
    final contentType =
        response.headers['content-type'] ?? 'unknown content type';
    final preview = response.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    final excerpt = preview.length > 180
        ? '${preview.substring(0, 180)}…'
        : preview;
    final detail = excerpt.isEmpty ? '' : ' Response: $excerpt';
    return '$prefix (HTTP ${response.statusCode}, $contentType).$detail';
  }
}
