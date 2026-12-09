import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'screens/auth/splash_screen.dart';
import 'widgets/common/chatbot_overlay.dart';

void main() {
  runApp(const ARIDOCSApp());
}

class ARIDOCSApp extends StatelessWidget {
  const ARIDOCSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ARIDOCS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
      builder: (context, child) =>
          ChatbotOverlayHost(child: child ?? const SizedBox.shrink()),
    );
  }
}
