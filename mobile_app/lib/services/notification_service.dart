import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:mobile_app/services/api_service.dart';

// --- This part is for handling background/terminated messages ---
// It must be a top-level function (not inside a class)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // We just print the message ID for now.
  print("Handling a background message: ${message.messageId}");
}

class NotificationService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final ApiService _apiService = ApiService();

  // --- NEW: A variable to hold our navigation function ---
  void Function(String userId, String alertId)? _onNotificationTapped;

  /// Initializes the notification service.
  /// Asks for permissions and sets up handlers.
  Future<void> initNotifications() async {
    // 1. Request permission from the user
    await _requestPermission();

    // 2. Get the FCM token and send it to the backend
    await _getTokenAndSendToServer();

    // 3. Set up listeners for incoming messages
    _setupListeners();
  }

  // --- NEW: This is the function AppScaffold will call ---
  /// Stores the navigation callback function
  void setupNotificationNavigation(
    void Function(String userId, String alertId) onTapped,
  ) {
    _onNotificationTapped = onTapped;
  }

  /// Asks the user for notification permissions.
  Future<void> _requestPermission() async {
    try {
      NotificationSettings settings = await _fcm.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: true, // Important for a safety app
        provisional: false,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        print('User granted notification permission');
      } else if (settings.authorizationStatus ==
          AuthorizationStatus.provisional) {
        print('User granted provisional permission');
      } else {
        print('User declined or has not accepted permission');
      }
    } catch (e) {
      print('Error requesting notification permission: $e');
    }
  }

  /// Gets the device's FCM token and saves it to the user's profile
  /// via the backend.
  Future<void> _getTokenAndSendToServer() async {
    try {
      String? token = await _fcm.getToken();
      if (token != null) {
        print('FCM Token: $token');
        // Send this token to your Flask server
        bool success = await _apiService.updateFcmToken(token);
        if (success) {
          print('FCM token successfully sent to server.');
        } else {
          print('Failed to send FCM token to server.');
        }

        // Listen for token refreshes and send them too
        _fcm.onTokenRefresh.listen((newToken) {
          _apiService.updateFcmToken(newToken);
        });
      }
    } catch (e) {
      print('Error getting FCM token: $e');
    }
  }

  // --- NEW: Helper function to handle navigation ---
  void _handleNotificationTap(RemoteMessage message) {
    try {
      final String? userId = message.data['userId'];
      final String? alertId = message.data['alertId'];

      if (userId != null && alertId != null && _onNotificationTapped != null) {
        // Call the stored navigation function
        _onNotificationTapped!(userId, alertId);
      }
    } catch (e) {
      print('Error handling notification tap: $e');
    }
  }

  /// Sets up message listeners for foreground, background, and terminated states.
  void _setupListeners() {
    // --- 1. App is in the FOREGROUND ---
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('Got a message whilst in the foreground!');
      print('Message data: ${message.data}');
      // In the foreground, we might show a dialog instead of navigating
      // For now, we'll just print.
    });

    // --- 2. App is in the BACKGROUND ---
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // --- 3. App was TERMINATED and opened from notification ---
    _fcm.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        print(
          'App opened from terminated state by notification: ${message.data}',
        );
        _handleNotificationTap(message); // <-- UPDATED
      }
    });

    // --- 4. App was in BACKGROUND and opened from notification ---
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print(
        'App opened from background state by notification: ${message.data}',
      );
      _handleNotificationTap(message); // <-- UPDATED
    });
  }
}
