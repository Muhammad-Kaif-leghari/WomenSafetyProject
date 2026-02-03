import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/screens/onboarding/onboarding_screen.dart'; // <-- NEW IMPORT
import 'package:mobile_app/screens/wrapper.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart'; // <-- NEW IMPORT
import 'firebase_options.dart';

void main() async {
  // 1. Ensure all bindings are initialized
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Wait for Firebase to initialize
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 3. Check Onboarding Status
  // We check this BEFORE the app runs so we know which screen to show first.
  final prefs = await SharedPreferences.getInstance();
  final bool seenOnboarding = prefs.getBool('seenOnboarding') ?? false;

  // 4. Run the app, passing the status
  runApp(MyApp(seenOnboarding: seenOnboarding));
}

class MyApp extends StatelessWidget {
  final bool seenOnboarding; // New variable to hold the status

  const MyApp({super.key, required this.seenOnboarding});

  @override
  Widget build(BuildContext context) {
    // We use a StreamProvider to make the AuthService available
    // to all widgets below it (like the Wrapper)
    return StreamProvider.value(
      value: AuthService().authStateChanges,
      initialData: null,
      child: MaterialApp(
        title: 'Women Safety App',
        theme: ThemeData(
          primarySwatch: Colors.pink,
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
          useMaterial3: true,
          // Define a custom button theme to match your design
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.pink,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        debugShowCheckedModeBanner: false,
        // --- LOGIC TO CHOOSE STARTING SCREEN ---
        // If seenOnboarding is true -> Go to Wrapper (Login/Home)
        // If seenOnboarding is false -> Go to OnboardingScreen
        home: seenOnboarding ? const Wrapper() : const OnboardingScreen(),
      ),
    );
  }
}
