import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get the current user
  User? get currentUser => _auth.currentUser;

  // Get the auth state stream
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // --- NEW HELPER FUNCTION ---
  /// Normalizes a Pakistani phone number to E.164 format
  String _normalizePhone(String phone) {
    // Remove any non-digit characters
    String digitsOnly = phone.replaceAll(RegExp(r'\D'), '');

    // Check if it starts with 92 (country code)
    if (digitsOnly.startsWith('92')) {
      return '+$digitsOnly';
    }
    // Check if it starts with 0 (local format, e.g., 0300...)
    else if (digitsOnly.startsWith('0') && digitsOnly.length == 11) {
      // Remove the leading 0 and add +92
      return '+92${digitsOnly.substring(1)}';
    }
    // Check if it's a 10-digit number (e.g., 3001234567)
    else if (digitsOnly.length == 10) {
      // Just add +92
      return '+92$digitsOnly';
    }
    // If it's not a recognized format, return it as-is (or handle as error)
    // But for this project, we'll try to force it.
    // If it's a 9-digit number (e.g. 300123456)
    else if (digitsOnly.length == 9) {
      return '+92$digitsOnly';
    }

    // Fallback for other formats, just prepend +92
    // This handles the user typing 3001111111
    if (!digitsOnly.startsWith('+')) {
      return '+92$digitsOnly';
    }

    return phone; // Return original if already formatted
  }
  // --- END OF NEW FUNCTION ---

  // Sign up with Email & Password
  Future<User?> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    try {
      UserCredential result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      User? user = result.user;

      if (user != null) {
        // --- THIS IS THE UPDATED PART ---
        // Normalize the phone number before saving
        String normalizedPhone = _normalizePhone(phone.trim());
        // --- END OF UPDATE ---

        // After creating the user, let's store their additional details in Firestore.
        await _firestore.collection('users').doc(user.uid).set({
          'name': fullName, // Switched to 'name' to match backend
          'email': email,
          'phone': normalizedPhone, // --- USE THE NORMALIZED PHONE ---
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      return user;
    } on FirebaseAuthException catch (e) {
      // You can handle specific errors here if you want
      print(e.message);
      return null;
    }
  }

  // Sign in with Email & Password
  Future<User?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      UserCredential result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return result.user;
    } on FirebaseAuthException catch (e) {
      print(e.message);
      return null;
    }
  }

  // Send Password Reset Email
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      print(e.message);
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }
}
