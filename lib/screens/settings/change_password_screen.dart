import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/user_model.dart';
import '../../services/api/api_service.dart';
import '../../widgets/common/dms_app_bar.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({
    super.key,
    required this.user,
    required this.apiService,
  });

  final UserModel user;
  final ApiService apiService;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _key = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !(_key.currentState?.validate() ?? false)) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.apiService.changePassword(
        user: widget.user,
        currentPassword: _current.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      _current.clear();
      _new.clear();
      _confirm.clear();
      await _showResultDialog(
        title: 'Password updated',
        message: 'Your password has been changed successfully.',
        isSuccess: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      await _showResultDialog(
        title: 'Password not changed',
        message: error.message,
        isSuccess: false,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _showResultDialog({
    required String title,
    required String message,
    required bool isSuccess,
  }) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(
        isSuccess ? Icons.check_circle_outline : Icons.error_outline,
        color: isSuccess ? AppColors.approved : AppColors.rejected,
        size: 36,
      ),
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const DmsAppBar(title: 'Change Password'),
    body: Form(
      key: _key,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: AppColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CircleAvatar(
                    backgroundColor: AppColors.accentLight,
                    child: Icon(Icons.lock_reset, color: AppColors.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Keep your account secure',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Enter your current password, then choose and '
                          'confirm a new password.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: AppColors.textSecondary,
                                height: 1.45,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _passwordField(
            controller: _current,
            label: 'Current password',
            obscureText: _obscureCurrent,
            key: const ValueKey('change-password-current'),
            onVisibilityChanged: () =>
                setState(() => _obscureCurrent = !_obscureCurrent),
          ),
          const SizedBox(height: 14),
          _passwordField(
            controller: _new,
            label: 'New password',
            obscureText: _obscureNew,
            key: const ValueKey('change-password-new'),
            onVisibilityChanged: () =>
                setState(() => _obscureNew = !_obscureNew),
          ),
          const SizedBox(height: 14),
          _passwordField(
            controller: _confirm,
            label: 'Confirm new password',
            obscureText: _obscureConfirm,
            key: const ValueKey('change-password-confirm'),
            onVisibilityChanged: () =>
                setState(() => _obscureConfirm = !_obscureConfirm),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Confirm your new password';
              }
              return value != _new.text ? 'Passwords do not match' : null;
            },
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const ValueKey('change-password-submit'),
            onPressed: _isSubmitting ? null : _submit,
            icon: _isSubmitting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.lock_reset),
            label: Text(_isSubmitting ? 'Updating...' : 'Update password'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscureText,
    required Key key,
    required VoidCallback onVisibilityChanged,
    String? Function(String?)? validator,
  }) => TextFormField(
    key: key,
    controller: controller,
    obscureText: obscureText,
    enabled: !_isSubmitting,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: obscureText ? 'Show $label' : 'Hide $label',
        onPressed: onVisibilityChanged,
        icon: Icon(
          obscureText
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
        ),
      ),
    ),
    validator:
        validator ??
        (value) => value == null || value.isEmpty ? 'Required' : null,
  );
}
