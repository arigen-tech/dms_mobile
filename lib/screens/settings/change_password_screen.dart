import 'package:flutter/material.dart';
import '../../widgets/common/dms_app_bar.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _key = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const DmsAppBar(title: 'Change Password'),
    body: Form(
      key: _key,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _passwordField(_current, 'Current password'),
          const SizedBox(height: 12),
          _passwordField(_new, 'New password'),
          const SizedBox(height: 12),
          TextFormField(
            controller: _confirm,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm password'),
            validator: (value) =>
                value != _new.text ? 'Passwords do not match' : null,
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              if (!_key.currentState!.validate()) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Password change API is not connected yet.'),
                ),
              );
            },
            child: const Text('Update password'),
          ),
        ],
      ),
    ),
  );

  Widget _passwordField(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        obscureText: true,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value == null || value.isEmpty ? 'Required' : null,
      );
}
