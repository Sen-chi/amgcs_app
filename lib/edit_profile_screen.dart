import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'profile_screen.dart'; // To access the UserProfile model

class EditProfileScreen extends StatefulWidget {
  final UserProfile userProfile;

  const EditProfileScreen({super.key, required this.userProfile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers for editable fields
  late TextEditingController _emailController;
  late TextEditingController _contactNumberController;

  bool _isLoading = false;
  String? _updateError;

  final String _updateProfileApiUrl = 'https://amgcs.mostlysunnytech.com/update_profile.php';

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.userProfile.email ?? '');
    _contactNumberController = TextEditingController(text: widget.userProfile.contactNumber ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    _contactNumberController.dispose();
    super.dispose();
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _updateError = null;
    });

    try {
      final response = await http.post(
        Uri.parse(_updateProfileApiUrl),
        body: {
          'user_id': widget.userProfile.userId.toString(),
          'email': _emailController.text.trim(),
          'contact_number': _contactNumberController.text.trim(),
        },
      );

      if (!mounted) return;

      final body = jsonDecode(response.body);
      if (response.statusCode == 200 && body['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(body['message'] ?? 'Profile updated successfully!'), backgroundColor: Colors.green),
        );
        Navigator.pop(context, true); // Pop screen and signal success
      } else {
        setState(() => _updateError = body['message'] ?? 'A server error occurred.');
      }
    } catch (e) {
      if (mounted) setState(() => _updateError = 'Failed to connect to server: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
        backgroundColor: Colors.green[700],
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- MODIFICATION: Display Full Name in one line ---
              _buildReadOnlyInfo('Full Name', widget.userProfile.fullName),
              const Divider(height: 48),

              // --- Editable Fields ---
              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return 'Please enter your email address';
                  if (!RegExp(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$").hasMatch(value)) return 'Please enter a valid email';
                  return null;
                },
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _contactNumberController,
                decoration: const InputDecoration(
                  labelText: 'Contact Number',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 32),

              // --- Error and Submission Button ---
              if (_updateError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: Text(
                    _updateError!,
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                ),
              _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Save Changes', style: TextStyle(fontSize: 16)),
                onPressed: _updateProfile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green[700],
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Helper widget for displaying read-only information
  Widget _buildReadOnlyInfo(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: Colors.grey[600], fontSize: 14),
        ),
        const SizedBox(height: 4),
        Text(
          value.trim().isEmpty ? 'Not set' : value, // Show 'Not set' if the value is empty
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.normal),
        ),
      ],
    );
  }
}