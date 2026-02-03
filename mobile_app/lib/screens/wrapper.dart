import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/screens/auth/auth_screen.dart';
// 1. CHANGE THIS IMPORT
import 'package:mobile_app/screens/app_scaffold.dart';
import 'package:mobile_app/services/auth_service.dart';

class Wrapper extends StatelessWidget {
  const Wrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService().authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData) {
          // 2. CHANGE THIS LINE TO RETURN THE AppScaffold
          return const AppScaffold();
        } else {
          return const AuthScreen();
        }
      },
    );
  }
}
