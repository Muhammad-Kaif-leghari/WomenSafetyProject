import 'package:flutter/material.dart';
import 'package:mobile_app/screens/alerts/alert_viewer_screen.dart';
import 'package:mobile_app/screens/alerts/notifications_screen.dart'; // <-- NEW IMPORT
import 'package:mobile_app/screens/contacts/contacts_screen.dart';
import 'package:mobile_app/screens/history/history_screen.dart';
import 'package:mobile_app/screens/home/home_screen.dart';
import 'package:mobile_app/services/notification_service.dart';

class AppScaffold extends StatefulWidget {
  const AppScaffold({super.key});

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  int _selectedIndex = 0;
  final NotificationService _notificationService = NotificationService();
  late final List<Widget> _pages;

  void _goToContactsTab() {
    _onItemTapped(1);
  }

  @override
  void initState() {
    super.initState();
    _pages = <Widget>[
      HomeScreen(onAddContactsPressed: _goToContactsTab),
      const ContactsScreen(),
      const HistoryScreen(),
    ];
    _initializeNotifications();
  }

  void _initializeNotifications() async {
    _notificationService.initNotifications();
    _notificationService.setupNotificationNavigation((userId, alertId) {
      if (!mounted) return;
      // Redirect to the specific alert view when tapped
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) =>
              AlertViewerScreen(userId: userId, alertId: alertId),
        ),
      );
    });
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // --- NEW: AppBar with Bell Icon ---
      appBar: AppBar(
        title: const Text('Women Safety App'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () {
              // Open the Notifications Screen
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const NotificationsScreen(),
                ),
              );
            },
          ),
        ],
      ),

      // ----------------------------------
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(
            icon: Icon(Icons.group),
            label: 'Trusted Contacts',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history),
            label: 'Alert History',
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.pink,
        onTap: _onItemTapped,
      ),
    );
  }
}
