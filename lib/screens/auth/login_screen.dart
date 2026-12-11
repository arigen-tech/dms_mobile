import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_colors.dart';
import '../../models/user_model.dart';
import '../../navigation/app_shell.dart';
import '../legal/legal_documents_screen.dart';
import '../../services/api/api_service.dart';
import '../../services/credential_store.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.apiService, this.credentialStore});

  final ApiService? apiService;
  final CredentialStore? credentialStore;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _captchaController = TextEditingController();
  late final ApiService _apiService;
  late final bool _ownsApiService;
  late final CredentialStore _credentialStore;

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isRestoringCredentials = true;
  bool _isCredentialStorageBusy = false;
  bool _rememberCredentials = false;
  String _captchaCode = '';
  double? _mobileViewportWidth;
  double? _maxMobileViewportHeight;

  static const _captchaCharacters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final _random = Random.secure();

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _apiService = widget.apiService ?? ApiService();
    _credentialStore = widget.credentialStore ?? SecureCredentialStore();
    _generateCaptcha();
    _restoreCredentials();
  }

  Future<void> _restoreCredentials() async {
    try {
      final credentials = await _credentialStore.read();
      if (!mounted) return;
      if (credentials != null) {
        _usernameController.text = credentials.email;
        _passwordController.text = credentials.password;
      }
      setState(() {
        _rememberCredentials = credentials != null;
        _isRestoringCredentials = false;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() => _isRestoringCredentials = false);
      _showCredentialStorageWarning();
    }
  }

  Future<void> _updateRememberCredentials(bool remember) async {
    if (remember) {
      setState(() => _rememberCredentials = true);
      return;
    }
    setState(() {
      _rememberCredentials = false;
      _isCredentialStorageBusy = true;
    });
    try {
      await _credentialStore.clear();
    } on PlatformException {
      if (!mounted) return;
      setState(() => _rememberCredentials = true);
      _showCredentialStorageWarning();
    } finally {
      if (mounted) setState(() => _isCredentialStorageBusy = false);
    }
  }

  void _showCredentialStorageWarning() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Secure login storage is unavailable. You can still sign in, '
          'but credentials cannot be remembered.',
        ),
      ),
    );
  }

  void _generateCaptcha() {
    _captchaCode = List.generate(
      6,
      (_) => _captchaCharacters[_random.nextInt(_captchaCharacters.length)],
    ).join();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    if (_ownsApiService) _apiService.close();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _usernameController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter email and password')),
      );
      return;
    }
    if (_captchaController.text.trim().toUpperCase() != _captchaCode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the characters shown')),
      );
      _refreshCaptcha();
      return;
    }

    setState(() => _isLoading = true);
    try {
      final authenticatedUser = await _apiService.login(
        email: email,
        password: password,
      );
      String? credentialWarning;
      try {
        if (_rememberCredentials) {
          await _credentialStore.save(
            SavedCredentials(email: email, password: password),
          );
        } else {
          await _credentialStore.clear();
        }
      } on PlatformException {
        credentialWarning =
            'Signed in, but login details could not be saved securely.';
      }
      var user = authenticatedUser;
      if (user.isActive == false) {
        final activateAccount = await _confirmAccountActivation();
        if (!mounted || activateAccount != true) return;
        await _apiService.updateEmployeeStatus(user: user, isActive: true);
        user = user.withRole(user.role, isActive: true);
      }
      String? profileWarning;
      try {
        user = await _apiService.getActiveRole(user: user);
      } on ApiException catch (error) {
        profileWarning = error.message;
      }
      if (!mounted) return;
      final selectedRole = await _chooseRole(user);
      if (!mounted || selectedRole == null) return;
      user = user.withRole(selectedRole);
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => AppShell(user: user)),
      );
      if (profileWarning != null || credentialWarning != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                [
                  ?credentialWarning,
                  if (profileWarning != null)
                    'Signed in. Could not load the active role profile: '
                        '$profileWarning',
                ].join(' '),
              ),
            ),
          );
        });
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      await _showLoginError(error);
      _refreshCaptcha();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showLoginError(ApiException error) {
    final message = error.message.toLowerCase();
    final isInactive =
        message.contains('inactive') ||
        message.contains('deactivated') ||
        message.contains('disabled') ||
        message.contains('not active');
    final isCredentials =
        !isInactive &&
        (error.statusCode == 401 ||
            message.contains('invalid username or password') ||
            message.contains('invalid email or password') ||
            message.contains('incorrect email or password') ||
            message.contains('invalid credentials') ||
            message.contains('wrong password'));
    final title = isInactive
        ? 'Account inactive'
        : isCredentials
        ? 'Sign-in unsuccessful'
        : 'Unable to sign in';
    final content = isInactive
        ? 'Your account is currently deactivated. Please contact your '
              'organization administrator or IT support to restore access.'
        : isCredentials
        ? 'The email or password is incorrect. Check your details and try '
              'again. Passwords are case-sensitive.'
        : error.message;

    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          isInactive
              ? Icons.person_off_outlined
              : isCredentials
              ? Icons.lock_outline
              : Icons.error_outline,
          color: isInactive || isCredentials
              ? AppColors.rejected
              : AppColors.primary,
        ),
        title: Text(title),
        content: Text(content),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmAccountActivation() => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Activate your account?'),
      content: const Text(
        'Your account exists, but it is currently deactivated. '
        'Would you like to activate it and continue?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Yes, activate'),
        ),
      ],
    ),
  );

  Future<UserRole?> _chooseRole(UserModel user) async {
    final roles = user.availableRoles.isEmpty
        ? [user.role]
        : user.availableRoles;
    if (roles.length == 1) return roles.single;
    var selectedRole = user.role;

    return showDialog<UserRole>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Choose your role'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final role in roles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    selectedRole == role
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selectedRole == role
                        ? AppColors.accent
                        : AppColors.textSecondary,
                  ),
                  title: Text(_roleLabel(role)),
                  selected: selectedRole == role,
                  onTap: () => setDialogState(() => selectedRole = role),
                ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(selectedRole),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  String _roleLabel(UserRole role) => switch (role) {
    UserRole.systemAdmin => 'Admin',
    UserRole.branchAdmin => 'Branch Admin',
    UserRole.departmentAdmin => 'Department Admin',
    UserRole.user => 'User',
  };

  void _refreshCaptcha() {
    setState(() {
      _generateCaptcha();
      _captchaController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 900;

          if (isDesktop) {
            final compact = constraints.maxHeight < 780;
            return Row(
              children: [
                Expanded(
                  flex: 5,
                  child: _brandingPanel(compact: constraints.maxHeight < 640),
                ),
                Expanded(flex: 5, child: _loginPanel(compact: compact)),
              ],
            );
          }

          return SafeArea(
            child: ColoredBox(
              color: Colors.white,
              child: LayoutBuilder(
                builder: (context, mobileConstraints) {
                  if (_mobileViewportWidth == null ||
                      (_mobileViewportWidth! - mobileConstraints.maxWidth)
                              .abs() >
                          1) {
                    _mobileViewportWidth = mobileConstraints.maxWidth;
                    _maxMobileViewportHeight = mobileConstraints.maxHeight;
                  } else if (mobileConstraints.maxHeight >
                      (_maxMobileViewportHeight ?? 0)) {
                    _maxMobileViewportHeight = mobileConstraints.maxHeight;
                  }
                  final keyboardVisible =
                      MediaQuery.viewInsetsOf(context).bottom > 0 ||
                      (_maxMobileViewportHeight! - mobileConstraints.maxHeight >
                          120);

                  final fullHeight = _maxMobileViewportHeight!;
                  final headerHeight = min(fullHeight * 0.4, 320.0);
                  final backgroundHeight =
                      headerHeight + min(28.0, headerHeight * 0.1);
                  final headerOverlap = min(40.0, headerHeight * 0.14);
                  final formTop = headerHeight - headerOverlap;
                  final contentWidth = min(mobileConstraints.maxWidth, 430.0);

                  return TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: keyboardVisible ? 1.0 : 0.0),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    builder: (context, t, _) => Stack(
                      fit: StackFit.expand,
                      children: [
                        if (t < 1)
                          Positioned(
                            key: const ValueKey('login-branding-header'),
                            top: -backgroundHeight * t,
                            left: 0,
                            right: 0,
                            height: backgroundHeight,
                            child: _mobileBrandingHeader(
                              height: headerHeight,
                              backgroundHeight: backgroundHeight,
                            ),
                          ),
                        Positioned.fill(
                          key: const ValueKey('login-form'),
                          top: formTop * (1 - t),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: contentWidth,
                              child: SingleChildScrollView(
                                child: _loginContent(
                                  compact: true,
                                  mobile: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _mobileBrandingHeader({
    required double height,
    required double backgroundHeight,
  }) {
    return ClipPath(
      clipper: _BrandingHeaderClipper(),
      child: SizedBox(
        width: double.infinity,
        height: backgroundHeight,
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primaryDark, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: double.infinity,
              height: height,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  22,
                  0,
                  22,
                  min(24.0, height * 0.08),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: _brandIllustration(compact: true)),
                    if (height >= 80)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: min(36.0, height * 0.11),
                        ),
                        child: Text(
                          'Document & Data Flow\nManagement System',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: min(22.0, height * 0.075),
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _brandingPanel({bool compact = false}) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primaryDark,
            AppColors.primary,
            AppColors.primaryDark,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: EdgeInsets.all(compact ? 24 : 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DOCUMENT & DATA FLOW\nMANAGEMENT SYSTEM',
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 28 : 32,
              fontWeight: FontWeight.bold,
              height: 1.25,
              letterSpacing: compact ? 0.3 : 1,
            ),
          ),
          Expanded(
            child: compact
                ? Align(
                    alignment: Alignment.bottomCenter,
                    child: Icon(
                      Icons.folder_copy_rounded,
                      size: 128,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  )
                : _brandIllustration(),
          ),
          Text(
            'Secure • Organized • Accessible',
            style: TextStyle(
              color: Colors.white70,
              fontSize: compact ? 12 : 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _brandIllustration({bool compact = false}) {
    final size = compact ? 220.0 : 360.0;
    final illustrationHeight = compact ? 145.0 : 300.0;
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: size,
          height: illustrationHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.cloud_rounded,
                size: compact ? 100 : 150,
                color: Colors.white.withValues(alpha: 0.20),
              ),
              Positioned(
                right: compact ? 24 : 34,
                bottom: compact ? 12 : 24,
                child: Icon(
                  Icons.folder_rounded,
                  size: compact ? 100 : 150,
                  color: const Color(0xFFF4B64A).withValues(alpha: 0.95),
                ),
              ),
              Positioned(
                left: compact ? 28 : 44,
                top: compact ? 8 : 16,
                child: Icon(
                  Icons.description_rounded,
                  size: compact ? 120 : 190,
                  color: const Color(0xFFF8F9FC).withValues(alpha: 0.96),
                ),
              ),
              Positioned(
                left: compact ? 30 : 48,
                top: compact ? 64 : 95,
                child: Icon(
                  Icons.verified_rounded,
                  size: compact ? 64 : 100,
                  color: const Color(0xFF72B7FF),
                ),
              ),
              Positioned(
                right: compact ? 8 : 14,
                top: compact ? 48 : 78,
                child: Icon(
                  Icons.circle,
                  size: 12,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
              Positioned(
                left: compact ? 12 : 24,
                bottom: compact ? 20 : 36,
                child: Icon(
                  Icons.circle,
                  size: 10,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loginPanel({bool compact = false}) {
    return Container(
      width: double.infinity,
      color: AppColors.background,
      padding: EdgeInsets.symmetric(
        horizontal: 30,
        vertical: compact ? 12 : 24,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: min(constraints.maxWidth, 430.0),
              child: _loginContent(compact: compact),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loginContent({bool compact = false, bool mobile = false}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            const SizedBox(height: 10),
            const Text(
              'A R I D O C S',
              style: TextStyle(
                fontSize: 32,
                color: AppColors.accent,
                fontWeight: FontWeight.w500,
                letterSpacing: 6,
              ),
            ),
            const SizedBox(height: 6),
            _tagline(compact: false),
            const SizedBox(height: 35),
          ] else
            const SizedBox(height: 12),
          if (compact)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: mobile ? 22 : 13),
              child: _loginCard(compact: true, mobile: mobile),
            )
          else
            _loginCard(),
          SizedBox(height: compact ? 12 : 18),
          const Text(
            '© 2026 AGT. All rights reserved.',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LegalDocumentsScreen(
                      document: LegalDocumentType.privacyPolicy,
                    ),
                  ),
                ),
                child: const Text('Privacy Policy'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LegalDocumentsScreen(
                      document: LegalDocumentType.termsAndConditions,
                    ),
                  ),
                ),
                child: const Text('Terms & Conditions'),
              ),
            ],
          ),
          SizedBox(height: compact ? 4 : 12),
        ],
      ),
    );
  }

  Widget _loginCard({bool compact = false, bool mobile = false}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 16 : 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: compact ? 10 : 18,
            offset: Offset(0, compact ? 4 : 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact) ...[
            const Center(
              child: Text(
                'A R I D O C S',
                style: TextStyle(
                  fontSize: 24,
                  color: AppColors.accent,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 5,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Center(child: _tagline(compact: true)),
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  'Please sign in to your account',
                  style: TextStyle(
                    fontSize: compact ? 14 : 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(Icons.info, color: Colors.grey, size: compact ? 14 : 20),
            ],
          ),
          SizedBox(height: compact ? 7 : 25),
          _fieldLabel('Email'),
          SizedBox(height: compact ? 3 : 8),
          TextField(
            controller: _usernameController,
            readOnly: _isRestoringCredentials,
            decoration: _inputDecoration(
              hint: 'Enter your email',
              icon: Icons.email_outlined,
              compact: compact,
            ),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
          ),
          SizedBox(height: compact ? 8 : 18),
          _fieldLabel('Password'),
          SizedBox(height: compact ? 3 : 8),
          TextField(
            controller: _passwordController,
            readOnly: _isRestoringCredentials,
            obscureText: _obscurePassword,
            decoration: _inputDecoration(
              hint: 'Enter your password',
              icon: Icons.lock,
              compact: compact,
              suffix: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                icon: Icon(
                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                  color: compact ? AppColors.textSecondary : AppColors.accent,
                  size: 20,
                ),
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              key: const ValueKey('remember-login-checkbox'),
              value: _rememberCredentials,
              onChanged: _isRestoringCredentials || _isCredentialStorageBusy
                  ? null
                  : (value) {
                      if (value != null) _updateRememberCredentials(value);
                    },
              title: const Text('Remember me securely on this device'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
            ),
          ),
          SizedBox(height: compact ? 8 : 18),
          Row(
            children: [
              Expanded(child: _fieldLabel('Security Check')),
              const Flexible(
                child: Text(
                  'Type characters shown',
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 3 : 8),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: compact ? 40 : 55,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8EEF8),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFD0D7E2)),
                  ),
                  child: Center(
                    child: Text(
                      _captchaCode.split('').join(' '),
                      style: TextStyle(
                        fontSize: compact ? 20 : 24,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF111827),
                        letterSpacing: compact ? 5 : 8,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: compact ? 40 : 48,
                height: compact ? 40 : 55,
                child: IconButton(
                  onPressed: _refreshCaptcha,
                  tooltip: 'Refresh security check',
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    backgroundColor: const Color(0xFFE8EEF8),
                    side: const BorderSide(color: Color(0xFF60A5FA)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          TextField(
            controller: _captchaController,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: 'TYPE THE CHARACTERS YOU SEE',
              hintStyle: TextStyle(fontSize: compact ? 12 : 14),
              isDense: compact,
              contentPadding: EdgeInsets.symmetric(
                horizontal: compact ? 12 : 15,
                vertical: compact ? 10 : 15,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: const BorderSide(
                  color: AppColors.accent,
                  width: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isLoading || _isRestoringCredentials ? null : _login,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : mobile
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.login_rounded, size: 18),
                        SizedBox(width: 8),
                        Text('Login'),
                      ],
                    )
                  : const Text('Login'),
            ),
          ),
          SizedBox(height: compact ? 6 : 10),
        ],
      ),
    );
  }

  Widget _tagline({required bool compact}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'Solution for Generation Next',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: const Color(0xFF777777),
          fontStyle: FontStyle.italic,
          letterSpacing: 2,
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.primaryDark,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
    bool compact = false,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: compact ? 12 : 14),
      prefixIcon: Icon(
        icon,
        color: compact ? AppColors.textSecondary : AppColors.accent,
        size: 20,
      ),
      isDense: compact,
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 10 : 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
      ),
    );
  }
}

class _BrandingHeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    return Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - 18)
      ..quadraticBezierTo(
        size.width * 0.52,
        size.height + 16,
        0,
        size.height - 12,
      )
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
