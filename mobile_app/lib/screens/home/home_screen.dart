import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:sensors_plus/sensors_plus.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onAddContactsPressed;

  const HomeScreen({super.key, required this.onAddContactsPressed});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isAlertActive = false;
  String _userName = 'User';
  Timer? _alertTimer;
  int _secondsActive = 0;

  // Shake Detection
  StreamSubscription? _accelerometerSubscription;
  static const double _shakeThresholdGravity = 2.7;
  int _shakeCount = 0;
  DateTime? _lastShakeTime;

  final String _userId = FirebaseAuth.instance.currentUser!.uid;
  final ApiService _apiService = ApiService();

  @override
  void initState() {
    super.initState();
    _fetchUserName();
    _initShakeDetector();
  }

  @override
  void dispose() {
    _alertTimer?.cancel();
    _accelerometerSubscription?.cancel();
    super.dispose();
  }

  // --- MANUAL SHAKE DETECTION ---
  void _initShakeDetector() {
    _accelerometerSubscription = userAccelerometerEvents.listen((
      UserAccelerometerEvent event,
    ) {
      double gForce =
          sqrt(event.x * event.x + event.y * event.y + event.z * event.z) / 9.8;

      if (gForce > _shakeThresholdGravity) {
        DateTime now = DateTime.now();
        if (_lastShakeTime != null &&
            now.difference(_lastShakeTime!).inMilliseconds < 500) {
          return;
        }

        _lastShakeTime = now;
        _shakeCount++;

        if (_shakeCount >= 1) {
          _shakeCount = 0;
          // Only trigger if no alert is active AND no dialog is currently open
          if (!_isAlertActive && ModalRoute.of(context)?.isCurrent == true) {
            _handleShakeEvent();
          }
        }
      }
    });
  }

  Future<void> _handleShakeEvent() async {
    final hasContacts = await _hasTrustedContacts();
    if (!hasContacts) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Shake detected, but no trusted contacts added!'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (mounted) {
      // Show the Custom Shake Dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          return ShakeAlertConfirmationDialog(
            onSend: () {
              // Trigger panic WITHOUT showing another loading spinner
              // because the Dialog is showing the success GIF.
              _triggerPanic(showLoading: false);
            },
          );
        },
      );
    }
  }
  // --- END SHAKE DETECTION ---

  void _fetchUserName() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_userId)
          .get();
      if (doc.exists && doc.data()!.containsKey('name')) {
        setState(() {
          _userName = doc.data()!['name'] ?? 'User';
        });
      }
    } catch (e) {
      print("Error fetching user name: $e");
    }
  }

  Future<bool> _hasTrustedContacts() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(_userId)
          .collection('trustedContacts')
          .limit(1)
          .get();
      return snapshot.docs.isNotEmpty;
    } catch (e) {
      print("Error checking contacts: $e");
      return false;
    }
  }

  // --- UPDATED PANIC FUNCTION ---
  // Added 'showLoading' parameter to control the spinner
  Future<void> _triggerPanic({bool showLoading = true}) async {
    final hasContacts = await _hasTrustedContacts();
    if (!hasContacts) {
      _showErrorDialog(
        'No trusted contact added. Please add at least one contact to trigger an alert.',
      );
      return;
    }

    if (!mounted) return;

    // Only show the loading spinner if requested (manual press)
    if (showLoading) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
    }

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (showLoading && mounted) Navigator.pop(context); // Close spinner
        if (mounted) _showErrorDialog('Location services are disabled.');
        return;
      }

      var permission = await Permission.locationWhenInUse.request();
      if (!permission.isGranted) {
        if (showLoading && mounted) Navigator.pop(context); // Close spinner
        if (mounted) _showErrorDialog('Location permission is required.');
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      final alertId = await _apiService.panic(
        position.latitude,
        position.longitude,
      );

      if (mounted) {
        if (showLoading) Navigator.pop(context); // Close spinner

        if (alertId != null) {
          setState(() {
            _isAlertActive = true;
            _secondsActive = 0;
            _startTimer();
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Alert sent to your trusted contacts!'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          _showErrorDialog('Failed to send alert. Server returned null.');
        }
      }
    } catch (e) {
      if (mounted) {
        if (showLoading) Navigator.pop(context); // Close spinner
        print('Error in _triggerPanic: $e');
        _showErrorDialog('Failed to send alert: ${e.toString()}');
      }
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Action Required'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _cancelPanic() {
    setState(() {
      _isAlertActive = false;
      _alertTimer?.cancel();
    });
  }

  void _startTimer() {
    _alertTimer?.cancel();
    _alertTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _secondsActive++;
      });
    });
  }

  String _formatTimer(int seconds) {
    int minutes = seconds ~/ 60;
    int remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Hello, $_userName!'),
        actions: [
          IconButton(icon: const Icon(Icons.settings), onPressed: () {}),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => AuthService().signOut(),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(flex: 2),
              GestureDetector(
                onTap: _isAlertActive
                    ? null
                    : () => _triggerPanic(showLoading: true),
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    color: _isAlertActive ? Colors.red[700] : Colors.pink[200],
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _isAlertActive
                            ? Colors.red.withOpacity(0.5)
                            : Colors.pink.withOpacity(0.3),
                        blurRadius: 20,
                        spreadRadius: 10,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      'PANIC',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              if (_isAlertActive) ...[
                const Text(
                  'Emergency Alert Active',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                Text(
                  'Active for ${_formatTimer(_secondsActive)}',
                  style: const TextStyle(fontSize: 16, color: Colors.black54),
                ),
              ] else ...[
                const Text(
                  'You are Safe',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const Text(
                  'Press to notify trusted contacts instantly',
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                ),
              ],
              const Spacer(flex: 1),
              if (_isAlertActive) ...[
                ElevatedButton(
                  onPressed: _cancelPanic,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey[700],
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  child: const Text('Cancel Alert'),
                ),
              ] else ...[
                ElevatedButton(
                  onPressed: widget.onAddContactsPressed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.pink[50],
                    foregroundColor: Colors.pink,
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Add Trusted Contacts'),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_ios, size: 16),
                    ],
                  ),
                ),
              ],
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 🚀 NEW CUSTOM SHAKE DIALOG WIDGET 🚀 ---
class ShakeAlertConfirmationDialog extends StatefulWidget {
  final VoidCallback onSend;

  const ShakeAlertConfirmationDialog({super.key, required this.onSend});

  @override
  State<ShakeAlertConfirmationDialog> createState() =>
      _ShakeAlertConfirmationDialogState();
}

class _ShakeAlertConfirmationDialogState
    extends State<ShakeAlertConfirmationDialog> {
  int _countdown = 3;
  Timer? _timer;
  bool _showSuccess = false; // To toggle between countdown and GIF

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 1) {
        setState(() {
          _countdown--;
        });
      } else {
        // Countdown reached 0
        timer.cancel();
        _handleCompletion();
      }
    });
  }

  void _handleCompletion() {
    setState(() {
      _showSuccess = true; // Show the GIF
    });

    // Trigger the actual alert
    widget.onSend();

    // Close the dialog after seeing the GIF for 2 seconds
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // If success, show the Green Tick GIF
    if (_showSuccess) {
      return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/images/Success.gif', height: 100, width: 100),
              const SizedBox(height: 20),
              const Text(
                'Alert Sent!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Otherwise, show the Countdown
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
          SizedBox(width: 10),
          Text(
            'Shake Detected!',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Triggering alert in:',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 15),
          Text(
            '$_countdown',
            style: const TextStyle(
              fontSize: 60,
              fontWeight: FontWeight.w900,
              color: Colors.redAccent,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Tap Cancel to stop.',
            style: TextStyle(color: Colors.grey, fontSize: 14),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _timer?.cancel();
            Navigator.of(context).pop();
          },
          child: const Text(
            'CANCEL',
            style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
          ),
        ),
        ElevatedButton(
          onPressed: () {
            _timer?.cancel();
            _handleCompletion(); // Trigger success immediately
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: const Text('SEND NOW', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
