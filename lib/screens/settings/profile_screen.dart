import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/dashboard_model.dart';
import '../../models/user_model.dart';
import '../legal/legal_documents_screen.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/employee_avatar.dart';
import 'change_password_screen.dart';
import 'notification_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.onLogout,
    this.onOpenChat,
    this.onAccountDeactivated,
    this.showChatBubble = true,
    this.onShowChatBubbleChanged,
    this.apiService,
  });

  final UserModel user;
  final VoidCallback onLogout;
  final VoidCallback? onOpenChat;
  final VoidCallback? onAccountDeactivated;
  final bool showChatBubble;
  final ValueChanged<bool>? onShowChatBubbleChanged;
  final ApiService? apiService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ApiService _apiService;
  late final bool _ownsApiService;
  final _editFormKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _mobileController;
  EmployeeProfile? _profile;
  String? _error;
  bool _isLoading = true;
  bool _isEditing = false;
  bool _isSaving = false;
  bool _isUpdatingAccountStatus = false;

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _nameController = TextEditingController(text: widget.user.name);
    _emailController = TextEditingController(text: widget.user.email);
    _mobileController = TextEditingController();
    _loadProfile();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final profile = await _apiService.getEmployeeProfile(user: widget.user);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        if (!_isEditing) {
          _setEditFields(profile);
        }
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  void _setEditFields(EmployeeProfile profile) {
    _nameController.text = profile.name;
    _emailController.text = profile.email;
    _mobileController.text = profile.mobile ?? '';
  }

  void _startEditing() {
    final profile = _profile;
    if (profile == null) return;
    _setEditFields(profile);
    setState(() => _isEditing = true);
  }

  Future<void> _saveProfile() async {
    if (_isSaving || !(_editFormKey.currentState?.validate() ?? false)) return;
    final profile = _profile;
    final employeeCode = _nonEmpty(profile?.employeeCode);
    if (profile == null || employeeCode == null) {
      _showMessage('The profile does not include an employee ID.');
      return;
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final mobile = _mobileController.text.trim();
    setState(() => _isSaving = true);
    try {
      await _apiService.updateEmployeeProfile(
        user: widget.user,
        employeeCode: employeeCode,
        name: name,
        email: email,
        mobile: mobile,
      );
      if (!mounted) return;

      setState(() {
        _profile = profile.copyWith(name: name, email: email, mobile: mobile);
        _isEditing = false;
      });
      _showMessage('Profile updated.');
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _openLegalDocument(LegalDocumentType document) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LegalDocumentsScreen(document: document),
      ),
    );
  }

  Future<void> _deleteAccount() async {
    if (_isUpdatingAccountStatus) return;
    final shouldDeactivate = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This will deactivate your account and sign you out. '
          'You can reactivate it the next time you sign in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rejected),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (shouldDeactivate != true || !mounted) return;

    setState(() => _isUpdatingAccountStatus = true);
    try {
      await _apiService.updateEmployeeStatus(
        user: widget.user,
        isActive: false,
      );
      if (!mounted) return;
      final onAccountDeactivated = widget.onAccountDeactivated;
      if (onAccountDeactivated != null) {
        onAccountDeactivated();
      } else {
        widget.onLogout();
      }
    } on ApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isUpdatingAccountStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final name = _nonEmpty(profile?.name) ?? widget.user.name;
    final role = _nonEmpty(profile?.roleName) ?? widget.user.roleLabel;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (_isLoading) const LinearProgressIndicator(),
        if (_error != null)
          Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.border),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.cloud_off_outlined,
                color: AppColors.rejected,
              ),
              title: const Text('Profile could not be refreshed'),
              subtitle: Text(_error!),
              trailing: IconButton(
                tooltip: 'Retry profile',
                onPressed: _loadProfile,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
        Card(
          color: Colors.white,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: AppColors.border),
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primaryDark, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  children: [
                    EmployeeAvatar(
                      user: widget.user,
                      apiService: _apiService,
                      radius: 38,
                      backgroundColor: Colors.white,
                      iconColor: AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        role,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    if (_isEditing)
                      Form(
                        key: _editFormKey,
                        child: Column(
                          children: [
                            TextFormField(
                              key: const ValueKey('profile-name-field'),
                              controller: _nameController,
                              enabled: !_isSaving,
                              decoration: const InputDecoration(
                                labelText: 'Name',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? 'Enter your name'
                                  : null,
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              key: const ValueKey('profile-email-field'),
                              controller: _emailController,
                              enabled: !_isSaving,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon: Icon(Icons.mail_outline),
                              ),
                              validator: (value) {
                                final email = value?.trim() ?? '';
                                if (email.isEmpty || !email.contains('@')) {
                                  return 'Enter a valid email address';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              key: const ValueKey('profile-mobile-field'),
                              controller: _mobileController,
                              enabled: !_isSaving,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Mobile',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? 'Enter your mobile number'
                                  : null,
                            ),
                          ],
                        ),
                      )
                    else ...[
                      _profileInfoRow(
                        'Email address',
                        _nonEmpty(profile?.email) ?? widget.user.email,
                        Icons.mail_outline,
                      ),
                      if (_nonEmpty(profile?.mobile) case final mobile?)
                        _profileInfoRow('Mobile number', mobile, Icons.phone),
                      if (_nonEmpty(profile?.employeeCode) case final code?)
                        _profileInfoRow(
                          'Employee ID',
                          code,
                          Icons.badge_outlined,
                        ),
                      if (_nonEmpty(profile?.branchName) case final branch?)
                        _profileInfoRow(
                          'Branch',
                          branch,
                          Icons.account_tree_outlined,
                        ),
                      if (_nonEmpty(profile?.departmentName)
                          case final department?)
                        _profileInfoRow(
                          'Department',
                          department,
                          Icons.business_outlined,
                        ),
                    ],
                    if (profile != null) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: _isEditing
                            ? Wrap(
                                spacing: 8,
                                alignment: WrapAlignment.end,
                                children: [
                                  OutlinedButton(
                                    onPressed: _isSaving
                                        ? null
                                        : () => setState(
                                            () => _isEditing = false,
                                          ),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton.icon(
                                    key: const ValueKey('profile-save-button'),
                                    onPressed: _isSaving ? null : _saveProfile,
                                    icon: _isSaving
                                        ? const SizedBox.square(
                                            dimension: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.save_outlined),
                                    label: const Text('Save changes'),
                                  ),
                                ],
                              )
                            : Align(
                                alignment: Alignment.centerRight,
                                child: OutlinedButton.icon(
                                  key: const ValueKey('profile-edit-button'),
                                  onPressed: _isLoading ? null : _startEditing,
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Edit Profile'),
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.privacy_tip_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('Privacy Policy'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    _openLegalDocument(LegalDocumentType.privacyPolicy),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.description_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('Terms & Conditions'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    _openLegalDocument(LegalDocumentType.termsAndConditions),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.accentLight,
                  child: Icon(
                    Icons.support_agent_rounded,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text('Talk to ARI chatbot'),
                subtitle: const Text('Get help with the document system'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.onOpenChat,
              ),
              if (widget.onShowChatBubbleChanged != null) ...[
                const Divider(height: 1),
                SwitchListTile(
                  key: const ValueKey('profile-chat-bubble-toggle'),
                  secondary: const Icon(
                    Icons.chat_bubble_outline,
                    color: AppColors.primary,
                  ),
                  title: const Text('Show floating chat button'),
                  subtitle: const Text('Keep the draggable button on screen'),
                  value: widget.showChatBubble,
                  onChanged: widget.onShowChatBubbleChanged,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.surface,
                  child: Icon(Icons.lock_outline, color: AppColors.primary),
                ),
                title: const Text('Change Password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ChangePasswordScreen(
                      user: widget.user,
                      apiService: _apiService,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.surface,
                  child: Icon(
                    Icons.notifications_outlined,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text('Notifications'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NotificationScreen(
                      user: widget.user,
                      apiService: _apiService,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                key: const ValueKey('profile-logout-button'),
                leading: CircleAvatar(
                  backgroundColor: AppColors.rejected.withValues(alpha: .1),
                  child: const Icon(Icons.logout, color: AppColors.rejected),
                ),
                title: const Text('Log out'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.onLogout,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border),
          ),
          child: ListTile(
            key: const ValueKey('profile-delete-account-button'),
            leading: CircleAvatar(
              backgroundColor: AppColors.rejected.withValues(alpha: .1),
              child: const Icon(
                Icons.delete_outline,
                color: AppColors.rejected,
              ),
            ),
            title: const Text('Delete account'),
            subtitle: const Text('Deactivate your account and sign out'),
            trailing: _isUpdatingAccountStatus
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _isUpdatingAccountStatus ? null : _deleteAccount,
          ),
        ),
      ],
    );
  }

  Widget _profileInfoRow(String label, String value, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, size: 20, color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    ),
  );

  String? _nonEmpty(String? value) =>
      value == null || value.trim().isEmpty ? null : value;
}
