import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:expert_professional/theme/app_theme.dart';
import 'package:expert_professional/screens/expert_onboarding_screens.dart';
import 'package:expert_professional/providers/auth_provider.dart';
import 'package:expert_professional/screens/expert_dashboard_screen.dart';
import 'package:expert_professional/services/foreground_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize ForegroundService singleton and method call handlers
  ForegroundService();

  // Custom error handler to prevent blank grey screens in release mode
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFF0F172A),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.refresh_rounded, size: 48, color: Color(0xFFFFC107)),
              const SizedBox(height: 16),
              const Text(
                'Something went wrong',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                details.exceptionAsString(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  };
  
  runApp(
    ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      child: const ConnectaXApp(),
    ),
  );
}

class ConnectaXApp extends StatelessWidget {
  const ConnectaXApp({super.key});

  @override
  Widget build(BuildContext context) {
    print(">>> CONNECTAX_DEBUG: ConnectaXApp.build() called");
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'ConnectaX Expert Console',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const LauncherScreen(),
    );
  }
}

class LauncherScreen extends StatelessWidget {
  const LauncherScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        print(">>> CONNECTAX_DEBUG: LauncherScreen.build() isInitialized=${auth.isInitialized}, isLoggedIn=${auth.isLoggedIn}, user=${auth.user}");
        if (!auth.isInitialized) {
          return const Scaffold(
            backgroundColor: Color(0xFF08080A),
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFFFFC107)),
            ),
          );
        }

        if (!auth.isLoggedIn) {
          return const ExpertLandingScreen();
        }

        final user = auth.user ?? {};
        if (user['name'] == null || user['name'].toString().isEmpty) {
          return const TellUsAboutYouScreen();
        }

        return const ExpertDashboardScreen();
      },
    );
  }
}
