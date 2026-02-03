import 'package:flutter/material.dart';
import 'package:mobile_app/services/api_service.dart';

class AddContactScreen extends StatefulWidget {
  const AddContactScreen({super.key});

  @override
  State<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends State<AddContactScreen> {
  final _phoneController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _apiService = ApiService();
  bool _isLoading = false;

  /// Normalizes a Pakistani phone number to E.164 format (+92...)
  String? _normalizePhone(String? phone) {
    if (phone == null || phone.isEmpty) return null;

    // Remove all non-digit characters
    String digits = phone.replaceAll(RegExp(r'\D'), '');

    if (digits.startsWith('0')) {
      // It's like 03001234567
      digits = digits.substring(1); // Remove leading 0
    }

    if (digits.length == 10) {
      // It's like 3001234567
      return '+92$digits';
    }

    if (digits.startsWith('92') && digits.length == 12) {
      // It's like 923001234567
      return '+$digits';
    }

    // Not a valid length
    return null;
  }

  /// Step 1: Check if the contact exists
  void _checkContact() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final normalizedPhone = _normalizePhone(_phoneController.text);

    if (normalizedPhone == null) {
      _showErrorDialog(
        'Invalid Phone Number',
        'Please enter a valid 10-digit Pakistani mobile number (e.g., 3001234567).',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await _apiService.checkContact(normalizedPhone);

      if (response.exists) {
        // User found, show confirmation
        _showConfirmationDialog(response.name!, response.userId!);
      } else {
        // User not found, show MVP limitation alert
        _showErrorDialog(
          'User Not Found',
          'This phone number is not registered on the app. You cannot add it as a trusted contact.',
        );
      }
    } catch (e) {
      _showErrorDialog('Error', 'An error occurred: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  /// Step 2: Add the contact after confirmation
  void _addContact(String contactUserId) async {
    // Close the confirmation dialog
    Navigator.of(context).pop();
    setState(() => _isLoading = true);

    try {
      final success = await _apiService.addContact(contactUserId);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Contact added successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        // Go back to the contacts list
        Navigator.of(context).pop();
      }
    } catch (e) {
      _showErrorDialog('Error', e.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // --- UI Dialogs ---

  void _showErrorDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            child: const Text('OK'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }

  void _showConfirmationDialog(String name, String userId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('User Found!'),
        content: Text('Do you want to add "$name" as a trusted contact?'),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          TextButton(
            child: const Text('Add'),
            onPressed: () => _addContact(userId),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Trusted Contact')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Text(
                'Enter the phone number of a user who is already registered with the app.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  prefixText: '+92 ',
                  hintText: '3001234567',
                  border: OutlineInputBorder(),
                  filled: true,
                ),
                keyboardType: TextInputType.phone,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a phone number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              _isLoading
                  ? const CircularProgressIndicator()
                  : SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.search),
                        label: const Text('Check & Add'),
                        onPressed: _checkContact,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          backgroundColor: Colors.pink, // Match your theme
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
