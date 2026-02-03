import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/screens/contacts/add_contact_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  // Get the current user's ID
  final String currentUserId = FirebaseAuth.instance.currentUser!.uid;

  // This stream listens to the 'trustedContacts' subcollection
  Stream<QuerySnapshot> _getContactsStream() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('trustedContacts')
        .orderBy('name') // Sort contacts alphabetically by name
        .snapshots();
  }

  // --- NEW FUNCTION: Shows the rename dialog ---
  Future<void> _showRenameDialog(String contactId, String currentName) async {
    final TextEditingController nameController = TextEditingController(
      text: currentName,
    );

    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Rename Contact'),
          content: TextFormField(
            controller: nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'New Name'),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('Save'),
              onPressed: () {
                final newName = nameController.text.trim();
                if (newName.isNotEmpty) {
                  // Call Firestore to update the name
                  FirebaseFirestore.instance
                      .collection('users')
                      .doc(currentUserId)
                      .collection('trustedContacts')
                      .doc(contactId) // Use the contact's UID as the doc ID
                      .update({
                        'name': newName,
                      }); // Update just the 'name' field

                  Navigator.of(context).pop(); // Close the dialog
                } else {
                  // Show an error if the name is empty
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Name cannot be empty')),
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }
  // --- END NEW FUNCTION ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trusted Contacts')),
      body: StreamBuilder<QuerySnapshot>(
        stream: _getContactsStream(),
        builder: (BuildContext context, AsyncSnapshot<QuerySnapshot> snapshot) {
          // Handle errors
          if (snapshot.hasError) {
            return const Center(
              child: Text('Something went wrong. Please try again.'),
            );
          }
          // Show a loading circle
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final contacts = snapshot.data!.docs;

          // Show a message if the list is empty
          if (contacts.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'You have no trusted contacts.\nPress the "+" button to add one.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.grey),
                ),
              ),
            );
          }

          // Build the list of contacts
          return ListView.builder(
            itemCount: contacts.length,
            itemBuilder: (context, index) {
              final contact = contacts[index];
              final data = contact.data() as Map<String, dynamic>;
              final String contactName = data['name'] ?? 'Unknown User';
              final String contactId = contact.id; // Get the document ID

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.pink[100],
                  child: Text(
                    contactName.isNotEmpty
                        ? contactName[0]
                        : '?', // Handle empty name
                    style: const TextStyle(color: Colors.pink),
                  ),
                ),
                title: Text(contactName), // Use the name from the subcollection
                subtitle: Text(data['phone'] ?? 'No phone'),
                trailing: Chip(
                  label: const Text('App User', style: TextStyle(fontSize: 12)),
                  backgroundColor: Colors.green[100],
                  labelStyle: TextStyle(color: Colors.green[800]),
                  padding: EdgeInsets.zero,
                ),
                // --- NEW TAP ACTION ---
                onTap: () {
                  _showRenameDialog(contactId, contactName);
                },
                // --- END NEW TAP ACTION ---
              );
            },
          );
        },
      ),
      // FAB logic remains the same
      floatingActionButton: StreamBuilder<QuerySnapshot>(
        stream: _getContactsStream(),
        builder: (context, snapshot) {
          final bool limitReached = (snapshot.data?.docs.length ?? 0) >= 3;

          return FloatingActionButton(
            onPressed: limitReached
                ? () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'You can only add up to 3 trusted contacts.',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AddContactScreen(),
                      ),
                    );
                  },
            backgroundColor: limitReached ? Colors.grey : Colors.pink,
            child: const Icon(Icons.add),
          );
        },
      ),
    );
  }
}
