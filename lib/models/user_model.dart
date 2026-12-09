enum UserRole { systemAdmin, branchAdmin, departmentAdmin, user }

class UserModel {
  const UserModel({
    required this.email,
    required this.name,
    required this.role,
    required this.id,
    required this.token,
    required this.refreshToken,
    required this.languageCode,
    this.currentRoleId,
    this.branchName,
    this.departmentName,
    this.availableRoles = const [],
  });

  final String email;
  final String name;
  final UserRole role;
  final int id;
  final String token;
  final String refreshToken;
  final String languageCode;
  final int? currentRoleId;
  final String? branchName;
  final String? departmentName;
  final List<UserRole> availableRoles;

  String get roleLabel => switch (role) {
    UserRole.systemAdmin => 'System Admin',
    UserRole.branchAdmin => 'Branch Admin',
    UserRole.departmentAdmin => 'Department Admin',
    UserRole.user => 'User',
  };

  UserModel withActiveRole({
    required String roleName,
    String? employeeName,
    String? branchName,
    String? departmentName,
    int? currentRoleId,
    Iterable<String> roleNames = const [],
  }) {
    final activeRole = parseRole(roleName);
    if (activeRole == null) {
      throw FormatException('Unsupported active role: $roleName');
    }
    final roles = roleNames.map(parseRole).whereType<UserRole>().toSet()
      ..add(activeRole);
    return UserModel(
      email: email,
      name: employeeName?.trim().isNotEmpty == true
          ? employeeName!.trim()
          : name,
      role: activeRole,
      id: id,
      token: token,
      refreshToken: refreshToken,
      languageCode: languageCode,
      currentRoleId: currentRoleId ?? this.currentRoleId,
      branchName: branchName,
      departmentName: departmentName,
      availableRoles: List.unmodifiable(roles),
    );
  }

  UserModel withRole(
    UserRole selectedRole, {
    int? currentRoleId,
    String? branchName,
    String? departmentName,
  }) => UserModel(
    email: email,
    name: name,
    role: selectedRole,
    id: id,
    token: token,
    refreshToken: refreshToken,
    languageCode: languageCode,
    currentRoleId: currentRoleId ?? this.currentRoleId,
    branchName: branchName ?? this.branchName,
    departmentName: departmentName ?? this.departmentName,
    availableRoles: availableRoles,
  );

  static UserRole? parseRole(String role) {
    final normalized = role.trim().toUpperCase();
    return switch (normalized) {
      'SYSTEM ADMIN' ||
      'SYSTEM_ADMIN' ||
      'SYSTEMADMIN' ||
      'ADMIN' => UserRole.systemAdmin,
      'BRANCH ADMIN' || 'BRANCH_ADMIN' || 'BRANCHADMIN' => UserRole.branchAdmin,
      'DEPARTMENT ADMIN' ||
      'DEPARTMENT_ADMIN' ||
      'DEPARTMENTADMIN' => UserRole.departmentAdmin,
      'USER' => UserRole.user,
      _ => null,
    };
  }

  factory UserModel.fromJson(
    Map<String, dynamic> json, {
    String? fallbackEmail,
  }) {
    final rawRole = (json['roles'] ?? json['role'] ?? 'USER')
        .toString()
        .toUpperCase();
    final role = parseRole(rawRole) ?? UserRole.user;

    return UserModel(
      email:
          (json['email'] ??
                  json['username'] ??
                  json['sub'] ??
                  fallbackEmail ??
                  '')
              .toString(),
      name: (json['name'] ?? json['fullName'] ?? 'ARIDOCS User').toString(),
      role: role,
      id: _asInt(json['id'] ?? json['employeeId']),
      token: (json['token'] ?? '').toString(),
      refreshToken: (json['refreshToken'] ?? '').toString(),
      languageCode: (json['languageCode'] ?? 'en').toString(),
      currentRoleId: _asOptionalInt(
        json['currentRoleId'] ?? json['currRoleId'] ?? json['roleId'],
      ),
      branchName: json['branchName']?.toString(),
      departmentName: json['departmentName']?.toString(),
    );
  }

  static int _asInt(dynamic value) =>
      value is int ? value : int.tryParse('$value') ?? 0;

  static int? _asOptionalInt(dynamic value) =>
      value == null ? null : int.tryParse(value.toString());
}
