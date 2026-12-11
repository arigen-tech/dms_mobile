import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../models/role_menu_item.dart';
import '../models/user_model.dart';
import '../screens/chatbot/chatbot_screen.dart';
import '../screens/admin/archival_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/documents/documents_screen.dart';
import '../screens/audit/audit_form_screen.dart';
import '../screens/reports/archive_reports_screen.dart';
import '../screens/reports/audit_reports_screen.dart';
import '../screens/reports/download_reports_screen.dart';
import '../screens/reports/retry_reports_screen.dart';
import '../screens/reports/reports_screen.dart';
import '../screens/reports/trash_reports_screen.dart';
import '../screens/reports/upload_reports_screen.dart';
import '../screens/reports/user_reports_screen.dart';
import '../screens/settings/notification_screen.dart';
import '../screens/settings/profile_screen.dart';
import '../services/api/api_service.dart';
import '../widgets/common/chatbot_overlay.dart';
import '../widgets/common/employee_avatar.dart';
import 'role_navigation.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.user, this.apiService});
  final UserModel user;
  final ApiService? apiService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  late UserModel _user;
  late ApiService _apiService;
  late bool _ownsApiService;
  bool _isSwitchingRole = false;
  bool _isChatBubbleVisible = true;
  bool _isLoadingRoleNavigation = true;
  Set<String> _roleMenuUrls = const {};
  String? _roleNavigationError;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _configureChatbotOverlay();
    });
    _loadRoleNavigation();
  }

  @override
  void dispose() {
    ChatbotOverlayController.configuration.value = null;
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  void _configureChatbotOverlay() {
    ChatbotOverlayController.configuration.value = ChatbotOverlayConfig(
      onOpen: _openChat,
      isVisible: _isChatBubbleVisible,
      onVisibilityChanged: _setChatBubbleVisible,
    );
  }

  void _setChatBubbleVisible(bool visible) {
    if (!mounted) return;
    setState(() => _isChatBubbleVisible = visible);
    _configureChatbotOverlay();
  }

  Future<void> _switchRole(UserRole role) async {
    if (_isSwitchingRole || role == _user.role) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Switch role?'),
        content: Text(
          'Switch from ${_roleLabel(_user.role)} to ${_roleLabel(role)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Switch role'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final selectedDestination = _destinations[_selectedIndex].$3;
    setState(() => _isSwitchingRole = true);
    try {
      final updatedUser = await _apiService.switchRole(
        user: _user,
        targetRole: role,
      );
      if (mounted) {
        setState(() {
          _user = updatedUser;
          _selectedIndex = _pageIndexForDestination(
            selectedDestination,
            updatedUser.role,
          );
          _roleMenuUrls = const {};
        });
        await _loadRoleNavigation();
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isSwitchingRole = false);
    }
  }

  int _pageIndexForDestination(String destination, UserRole role) =>
      switch (destination) {
        'Documents' => 1,
        'Audit & Reports' => 2,
        'Archival' => role == UserRole.systemAdmin ? 3 : 0,
        'Profile' => role == UserRole.systemAdmin ? 4 : 3,
        _ => 0,
      };

  Future<void> _loadRoleNavigation() async {
    final user = _user;
    setState(() {
      _isLoadingRoleNavigation = true;
      _roleNavigationError = null;
      _roleMenuUrls = const {};
    });
    try {
      final items = await _apiService.getRoleNavigation(user: user);
      if (!mounted || user != _user) return;
      setState(() {
        _roleMenuUrls = RoleMenuItem.urlsIn(items);
        _isLoadingRoleNavigation = false;
      });
    } on ApiException catch (error) {
      if (!mounted || user != _user) return;
      setState(() {
        _roleNavigationError = error.message;
        _isLoadingRoleNavigation = false;
      });
    }
  }

  void _openProfile() {
    setState(() => _selectedIndex = _destinations.length - 1);
  }

  Widget _profileAvatar({required double radius}) => EmployeeAvatar(
    user: _user,
    apiService: _apiService,
    radius: radius,
    backgroundColor: Colors.transparent,
    iconColor: Colors.white,
    icon: Icons.account_circle_outlined,
  );

  Future<void> _confirmLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (shouldLogout == true && mounted) {
      _logout();
    }
  }

  void _logout() {
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  void _openChat() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ChatbotScreen(languageCode: _user.languageCode),
    ),
  );

  void _openNotifications() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => NotificationScreen(user: _user, apiService: _apiService),
    ),
  );

  void _openReport(String report) {
    final screen = switch (report) {
      'audit-form' => AuditFormScreen(user: _user, apiService: _apiService),
      'uploads' => UploadReportsScreen(user: _user, apiService: _apiService),
      'archived' => ArchiveReportsScreen(user: _user, apiService: _apiService),
      'downloaded' => DownloadReportsScreen(
        user: _user,
        apiService: _apiService,
      ),
      'retrieves' => RetryReportsScreen(user: _user, apiService: _apiService),
      'trash-untrash' => TrashReportsScreen(
        user: _user,
        apiService: _apiService,
      ),
      'audits' => AuditReportsScreen(user: _user, apiService: _apiService),
      'user-details' => UserReportsScreen(user: _user, apiService: _apiService),
      _ => null,
    };
    if (screen == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  List<Widget> _pages({Widget? graphBottomNavigationBar}) => [
    DashboardScreen(
      user: _user,
      allowedMenuUrls: _roleMenuUrls,
      graphBottomNavigationBar: graphBottomNavigationBar,
    ),
    DocumentsScreen(
      user: _user,
      apiService: _apiService,
      allowedMenuUrls: _roleMenuUrls,
    ),
    ReportsScreen(user: _user, allowedMenuUrls: _roleMenuUrls),
    if (_user.role == UserRole.systemAdmin)
      ArchivalScreen(user: _user, apiService: _apiService),
    ProfileScreen(
      user: _user,
      onLogout: _confirmLogout,
      onAccountDeactivated: _logout,
      onOpenChat: _openChat,
      showChatBubble: _isChatBubbleVisible,
      onShowChatBubbleChanged: _setChatBubbleVisible,
    ),
  ];

  String _roleLabel(UserRole role) => switch (role) {
    UserRole.systemAdmin => 'Admin',
    UserRole.branchAdmin => 'Branch Admin',
    UserRole.departmentAdmin => 'Department Admin',
    UserRole.user => 'User',
  };

  PopupMenuItem<UserRole> _roleMenuItem(UserRole role) {
    final isCurrentRole = role == _user.role;
    return PopupMenuItem<UserRole>(
      value: role,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrentRole ? AppColors.accentLight : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _roleLabel(role),
                style: TextStyle(
                  color: isCurrentRole ? AppColors.primary : null,
                  fontWeight: isCurrentRole ? FontWeight.w700 : null,
                ),
              ),
            ),
            if (isCurrentRole) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: 'Current role',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check, color: Colors.white, size: 13),
                      SizedBox(width: 3),
                      Text(
                        'Current',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<(IconData, IconData, String)> get _destinations => [
    (Icons.dashboard_outlined, Icons.dashboard, 'Dashboard'),
    (Icons.folder_copy_outlined, Icons.folder_copy, 'Documents'),
    (Icons.fact_check_outlined, Icons.fact_check, 'Audit & Reports'),
    if (_user.role == UserRole.systemAdmin)
      (Icons.archive_outlined, Icons.archive, 'Archival'),
    (Icons.person_outline, Icons.person, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final compactHeader = constraints.maxWidth < 380;
      final mobileAdmin =
          constraints.maxWidth < 600 && _user.role == UserRole.systemAdmin;
      final destinations = _destinations;
      final bottomPageIndices = mobileAdmin
          ? const [0, 1, 2, 3]
          : List<int>.generate(destinations.length, (index) => index);
      NavigationBar buildNavigationBar({
        required int selectedIndex,
        required bool closeGraph,
      }) => NavigationBar(
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        backgroundColor: Colors.white,
        indicatorColor: AppColors.accentLight,
        selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
        onDestinationSelected: (index) {
          if (closeGraph) Navigator.of(context).pop();
          setState(() => _selectedIndex = bottomPageIndices[index]);
        },
        destinations: [
          for (var index = 0; index < destinations.length; index++)
            if (!(mobileAdmin && destinations[index].$3 == 'Profile'))
              NavigationDestination(
                icon: Icon(destinations[index].$1),
                selectedIcon: Icon(destinations[index].$2),
                label: destinations[index].$3,
              ),
        ],
      );
      final graphBottomNavigationBar = wide
          ? null
          : buildNavigationBar(selectedIndex: 0, closeGraph: true);
      final pages = _pages(graphBottomNavigationBar: graphBottomNavigationBar);
      final referenceHeader = _selectedIndex < pages.length - 1;
      final page = IndexedStack(index: _selectedIndex, children: pages);
      final selectedBottomIndex = bottomPageIndices.indexOf(_selectedIndex);
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: referenceHeader
              ? (wide ? 84 : 72)
              : constraints.maxWidth < 600
              ? 58
              : 64,
          backgroundColor: referenceHeader
              ? AppColors.primary
              : mobileAdmin
              ? AppColors.primary
              : AppColors.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: mobileAdmin && _selectedIndex == pages.length - 1
              ? IconButton(
                  tooltip: 'Back to dashboard',
                  onPressed: () => setState(() => _selectedIndex = 0),
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          bottom: mobileAdmin || referenceHeader
              ? null
              : const PreferredSize(
                  preferredSize: Size.fromHeight(1),
                  child: Divider(height: 1),
                ),
          foregroundColor: mobileAdmin || referenceHeader ? Colors.white : null,
          title: referenceHeader
              ? Text(
                  _destinations[_selectedIndex].$3,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: wide
                        ? 28
                        : compactHeader
                        ? 18
                        : 20,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : constraints.maxWidth < 600
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _destinations[_selectedIndex].$3,
                      style:
                          const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ).copyWith(
                            color: mobileAdmin
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                    ),
                    if (!mobileAdmin)
                      Text(
                        _roleLabel(_user.role),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                  ],
                )
              : Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.accentLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.menu_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _destinations[_selectedIndex].$3,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'Document Management System',
                          style: TextStyle(
                            color: AppColors.textSecondary.withValues(
                              alpha: .85,
                            ),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
          actions: referenceHeader
              ? [
                  PopupMenuButton<UserRole>(
                    tooltip: 'Switch role',
                    padding: EdgeInsets.zero,
                    enabled: !_isSwitchingRole,
                    onSelected: _switchRole,
                    itemBuilder: (context) {
                      final roles = _user.availableRoles.isEmpty
                          ? [_user.role]
                          : _user.availableRoles;
                      return roles.map(_roleMenuItem).toList();
                    },
                    child: Container(
                      width: wide
                          ? 190
                          : compactHeader
                          ? 88
                          : 116,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Switch Role',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: wide
                                        ? 14
                                        : compactHeader
                                        ? 12
                                        : 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Colors.white,
                                size: wide
                                    ? 20
                                    : compactHeader
                                    ? 14
                                    : 16,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Profile',
                    onPressed: _openProfile,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints.tightFor(
                      width: compactHeader ? 42 : 48,
                      height: 48,
                    ),
                    icon: _profileAvatar(radius: wide ? 17 : 15),
                  ),
                  Container(
                    width: 1,
                    height: 40,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: Colors.white.withValues(alpha: 0.24),
                  ),
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: _openNotifications,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints.tightFor(
                      width: compactHeader ? 42 : 48,
                      height: 48,
                    ),
                    icon: Icon(
                      Icons.notifications_outlined,
                      size: wide ? 28 : 25,
                    ),
                  ),
                ]
              : mobileAdmin
              ? [
                  PopupMenuButton<UserRole>(
                    tooltip: 'Switch role',
                    enabled: !_isSwitchingRole,
                    onSelected: _switchRole,
                    itemBuilder: (context) {
                      final roles = _user.availableRoles.isEmpty
                          ? [_user.role]
                          : _user.availableRoles;
                      return roles.map(_roleMenuItem).toList();
                    },
                    child: SizedBox(
                      width: 92,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _user.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  height: 1,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Text(
                                'Switch Role',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_selectedIndex != pages.length - 1)
                    IconButton(
                      tooltip: 'Profile',
                      onPressed: _openProfile,
                      icon: _profileAvatar(radius: 17),
                    ),
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: _openNotifications,
                    icon: const Icon(Icons.notifications_outlined),
                  ),
                ]
              : [
                  if (constraints.maxWidth >= 700)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(
                        Icons.language_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: _openNotifications,
                    icon: const Icon(Icons.notifications_outlined),
                  ),
                  if (_user.role == UserRole.systemAdmin &&
                      _selectedIndex != pages.length - 1)
                    IconButton(
                      tooltip: 'Profile',
                      onPressed: _openProfile,
                      icon: _profileAvatar(radius: 17),
                    ),
                  PopupMenuButton<UserRole>(
                    tooltip: 'Switch role',
                    enabled: !_isSwitchingRole,
                    icon: _isSwitchingRole
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.switch_account_outlined),
                              if (constraints.maxWidth >= 700) ...[
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 78,
                                  child: Text(
                                    _user.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                    onSelected: _switchRole,
                    itemBuilder: (context) {
                      final roles = _user.availableRoles.isEmpty
                          ? [_user.role]
                          : _user.availableRoles;
                      return [
                        for (final role in roles)
                          PopupMenuItem<UserRole>(
                            value: role,
                            child: Row(
                              children: [
                                Icon(
                                  _user.role == role
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: _user.role == role
                                      ? AppColors.accent
                                      : AppColors.textSecondary,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Text(_roleLabel(role)),
                              ],
                            ),
                          ),
                      ];
                    },
                  ),
                ],
        ),
        body: Column(
          children: [
            if (_roleNavigationError != null)
              MaterialBanner(
                content: Text(
                  'Role-specific navigation could not be loaded: '
                  '$_roleNavigationError',
                ),
                actions: [
                  TextButton(
                    onPressed: _isLoadingRoleNavigation
                        ? null
                        : _loadRoleNavigation,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            Expanded(
              child: wide
                  ? Row(
                      children: [
                        _DesktopSidebar(
                          destinations: _destinations,
                          selectedIndex: _selectedIndex,
                          user: _user,
                          allowedMenuUrls: _roleMenuUrls,
                          onReportSelected: _openReport,
                          onSelected: (index) =>
                              setState(() => _selectedIndex = index),
                        ),
                        Expanded(
                          child: _isLoadingRoleNavigation
                              ? const Center(child: CircularProgressIndicator())
                              : page,
                        ),
                      ],
                    )
                  : _isLoadingRoleNavigation
                  ? const Center(child: CircularProgressIndicator())
                  : page,
            ),
          ],
        ),
        bottomNavigationBar:
            wide || (mobileAdmin && _selectedIndex == pages.length - 1)
            ? null
            : buildNavigationBar(
                selectedIndex: selectedBottomIndex,
                closeGraph: false,
              ),
      );
    },
  );
}

class _DesktopSidebar extends StatefulWidget {
  const _DesktopSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.user,
    required this.allowedMenuUrls,
    required this.onReportSelected,
    required this.onSelected,
  });

  final List<(IconData, IconData, String)> destinations;
  final int selectedIndex;
  final UserModel user;
  final Set<String> allowedMenuUrls;
  final ValueChanged<String> onReportSelected;
  final ValueChanged<int> onSelected;

  @override
  State<_DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<_DesktopSidebar> {
  bool _reportsExpanded = false;
  bool _documentReportsExpanded = true;
  bool _userReportsExpanded = true;

  bool get _canViewAuditForm =>
      widget.user.role == UserRole.systemAdmin ||
      widget.allowedMenuUrls.contains('/audit-form');
  bool get _canViewDocumentReports =>
      widget.user.role == UserRole.systemAdmin ||
      widget.allowedMenuUrls.contains('/documentreport');
  bool get _canViewUserReports =>
      RoleNavigation.canViewUserReports(widget.user.role);

  Widget _destination(int index) {
    final item = widget.destinations[index];
    final active = index == widget.selectedIndex;
    final isReports = item.$3 == 'Audit & Reports';
    final expanded = isReports && active && _reportsExpanded;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          widget.onSelected(index);
          if (isReports) {
            setState(() => _reportsExpanded = !_reportsExpanded);
          } else {
            setState(() => _reportsExpanded = false);
          }
        },
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .09),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Icon(
                active ? item.$2 : item.$1,
                size: 20,
                color: active
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: .86),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  item.$3,
                  style: TextStyle(
                    color: active ? AppColors.primaryDark : Colors.white,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              Icon(
                isReports
                    ? expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.chevron_right_rounded
                    : Icons.chevron_right_rounded,
                color: active
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: .55),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportEntry(
    String title,
    IconData icon,
    String route, {
    bool nested = false,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: () => widget.onReportSelected(route),
      borderRadius: BorderRadius.circular(7),
      child: Padding(
        padding: EdgeInsets.fromLTRB(nested ? 46 : 24, 10, 10, 10),
        child: Row(
          children: [
            Icon(icon, size: 17, color: Colors.white.withValues(alpha: .86)),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _reportGroup(
    String title,
    IconData icon,
    bool expanded,
    VoidCallback onTap,
    List<Widget> children,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Material(
        color: Colors.white.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
            child: Row(
              children: [
                Icon(icon, size: 17, color: Colors.white.withValues(alpha: .9)),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.chevron_right_rounded,
                  size: 18,
                  color: Colors.white.withValues(alpha: .65),
                ),
              ],
            ),
          ),
        ),
      ),
      if (expanded) ...children,
    ],
  );

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('desktop-sidebar'),
    width: 268,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: [AppColors.sidebar, AppColors.sidebarDark],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(25, 25, 20, 23),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: .10)),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A R I D O C S',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  letterSpacing: 5,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'A product of Arigen Technology Pvt. Ltd.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 20, 14, 13),
          child: Container(
            height: 43,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                SizedBox(width: 9),
                Text(
                  'Search menu...',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: widget.destinations.length,
            separatorBuilder: (_, _) => const SizedBox(height: 5),
            itemBuilder: (context, index) {
              final isReports =
                  widget.destinations[index].$3 == 'Audit & Reports';
              final reportsExpanded =
                  isReports &&
                  index == widget.selectedIndex &&
                  _reportsExpanded;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _destination(index),
                  if (reportsExpanded) ...[
                    if (_canViewAuditForm)
                      _reportEntry('Audit Form', Icons.edit_note, 'audit-form'),
                    if (_canViewDocumentReports)
                      _reportGroup(
                        'Document Reports',
                        Icons.description_outlined,
                        _documentReportsExpanded,
                        () => setState(
                          () => _documentReportsExpanded =
                              !_documentReportsExpanded,
                        ),
                        [
                          _reportEntry(
                            'Uploads',
                            Icons.upload_file,
                            'uploads',
                            nested: true,
                          ),
                          _reportEntry(
                            'Archived',
                            Icons.archive_outlined,
                            'archived',
                            nested: true,
                          ),
                          _reportEntry(
                            'Downloaded',
                            Icons.download_outlined,
                            'downloaded',
                            nested: true,
                          ),
                          _reportEntry(
                            'Retrives',
                            Icons.refresh,
                            'retrieves',
                            nested: true,
                          ),
                          _reportEntry(
                            'Trash/Untrash',
                            Icons.delete_outline,
                            'trash-untrash',
                            nested: true,
                          ),
                          _reportEntry(
                            'Audits',
                            Icons.fact_check_outlined,
                            'audits',
                            nested: true,
                          ),
                        ],
                      ),
                    if (_canViewUserReports)
                      _reportGroup(
                        'User Reports',
                        Icons.people_outline,
                        _userReportsExpanded,
                        () => setState(
                          () => _userReportsExpanded = !_userReportsExpanded,
                        ),
                        [
                          _reportEntry(
                            "User's Details",
                            Icons.person_outline,
                            'user-details',
                            nested: true,
                          ),
                        ],
                      ),
                  ],
                ],
              );
            },
          ),
        ),
        Container(
          margin: const EdgeInsets.all(14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: Colors.white.withValues(alpha: .18),
                child: const Icon(
                  Icons.person_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      widget.user.roleLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .7),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
