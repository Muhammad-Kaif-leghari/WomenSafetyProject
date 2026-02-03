import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

// A simple model for the CheckContact response
class ContactCheckResponse {
  final bool exists;
  final String? userId;
  final String? name;
  final String? phone;

  ContactCheckResponse({
    required this.exists,
    this.userId,
    this.name,
    this.phone,
  });

  factory ContactCheckResponse.fromJson(Map<String, dynamic> json) {
    return ContactCheckResponse(
      exists: json['exists'],
      userId: json['userId'],
      name: json['name'],
      phone: json['phone'],
    );
  }
}

class ApiService {
  // --- IMPORTANT ---
  // Use 'http://10.0.2.2:5000' for Android Emulator testing against a local Flask server.
  // Use 'http://127.0.0.1:5000' for iOS Simulator.
  // Replace with your deployed URL when in production.
  final String _baseUrl = 'https://kaiflaghari.pythonanywhere.com';

  // Helper function to get the current user's JWT token
  Future<String?> _getAuthToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      // Set forceRefresh to true to ensure a fresh, valid token
      return await user.getIdToken(true);
    }
    return null;
  }

  // Helper function to create authenticated headers
  Future<Map<String, String>> _getHeaders() async {
    final token = await _getAuthToken();
    if (token == null) {
      throw Exception('User not authenticated');
    }
    return {
      'Content-Type': 'application/json; charset=UTF-8',
      'Authorization': 'Bearer $token',
    };
  }

  /// Calls the backend to check if a user exists with the given phone number.
  Future<ContactCheckResponse> checkContact(String phone) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$_baseUrl/check_contact'),
        headers: headers,
        body: jsonEncode({'phone': phone}),
      );

      if (response.statusCode == 200) {
        return ContactCheckResponse.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to check contact: ${response.body}');
      }
    } catch (e) {
      print('Error in checkContact: $e');
      throw Exception('Failed to check contact: $e');
    }
  }

  /// Calls the backend to add a new trusted contact by their UID.
  Future<bool> addContact(String contactUserId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$_baseUrl/add_contact'),
        headers: headers,
        body: jsonEncode({'contactUserId': contactUserId}),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        return true;
      } else {
        // Handle specific errors from the backend
        final error = jsonDecode(response.body)['error'];
        throw Exception('Failed to add contact: $error');
      }
    } catch (e) {
      print('Error in addContact: $e');
      rethrow; // Re-throw the specific exception
    }
  }

  // --- 🚀 ADD THIS NEW FUNCTION 🚀 ---
  /// Sends the user's FCM token to the backend to be saved.
  Future<bool> updateFcmToken(String token) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$_baseUrl/update_fcm_token'),
        headers: headers,
        body: jsonEncode({'fcmToken': token}),
      );
      // 200 OK
      return response.statusCode == 200;
    } catch (e) {
      print('Error in updateFcmToken: $e');
      return false;
    }
  }

  // --- 🚀 AND ADD THIS NEW FUNCTION 🚀 ---
  /// Calls the backend to trigger a panic alert.
  Future<String?> panic(double latitude, double longitude) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$_baseUrl/panic'),
        headers: headers,
        body: jsonEncode({'latitude': latitude, 'longitude': longitude}),
      );

      if (response.statusCode == 201) {
        // 201 Created
        final data = jsonDecode(response.body);
        return data['alertId']; // Return the new alert ID
      } else {
        // Handle specific errors from the backend
        final error = jsonDecode(response.body)['error'];
        throw Exception('Failed to trigger panic: $error');
      }
    } catch (e) {
      print('Error in panic: $e');
      rethrow; // Re-throw the specific exception
    }
  }
}
