import '../models/user_model.dart';

class RoleNavigation {
  RoleNavigation._();

  static bool canManageUsers(UserRole role) =>
      role == UserRole.systemAdmin || role == UserRole.branchAdmin;

  static bool canManageOrganisation(UserRole role) =>
      role == UserRole.systemAdmin;

  static bool canViewUserReports(UserRole role) => role != UserRole.user;
}
