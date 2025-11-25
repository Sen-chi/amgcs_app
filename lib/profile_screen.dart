import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart'; // Corrected import
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:permission_handler/permission_handler.dart';
import 'main.dart';
import 'edit_profile_screen.dart';

// --- UserProfile Class (No Changes) ---
class UserProfile {
  final int userId;
  final String username;
  final String? email;
  final String? firstName;
  final String? middleName;
  final String? lastName;
  final String? contactNumber;
  final String? profilePictureUrl;
  final String? role;

  UserProfile({
    required this.userId,
    required this.username,
    this.email,
    this.firstName,
    this.middleName,
    this.lastName,
    this.contactNumber,
    this.profilePictureUrl,
    this.role,
  });

  String get fullName {
    if (firstName == null || firstName!.trim().isEmpty) {
      return username;
    }
    return [firstName, middleName, lastName]
        .where((s) => s != null && s.isNotEmpty)
        .join(' ');
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    // *** FIX 1: Made JSON parsing more robust like in your first code.
    // This handles cases where the server might return 'profile_picture_url' or 'profile_picture_filename'.
    final profileUrl = json['profile_picture_url'] ?? json['profile_picture_filename'];
    return UserProfile(
      userId: int.tryParse(json['user_id'].toString()) ?? 0,
      username: json['username'] ?? '',
      email: json['email'],
      firstName: json['first_name'],
      middleName: json['middle_name'],
      lastName: json['last_name'],
      contactNumber: json['contact_number'],
      profilePictureUrl: profileUrl,
      role: json['role'],
    );
  }
}

class ProfileScreen extends StatefulWidget {
  final int userId;
  const ProfileScreen({super.key, required this.userId});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  UserProfile? _userProfile;
  bool _isLoading = true;
  String? _profileError;
  File? _pickedImageFile;
  Uint8List? _pickedImageBytes;

  bool _isPickingImage = false;

  final String _fetchProfileApiUrl = 'https://amgcs.mostlysunnytech.com/mobile/fetch_user_profile.php';
  final String _uploadProfilePictureApiUrl = 'https://amgcs.mostlysunnytech.com/mobile/upload_profile_picture.php';
  final String _imageBaseUrl = 'https://amgcs.mostlysunnytech.com/mobile/uploads/profile_pictures/';

  @override
  void initState() {
    super.initState();
    _fetchProfileData();
  }

  Future<void> _fetchProfileData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _profileError = null;
    });

    try {
      // *** FIX 2: Added cache-busting to the profile fetch URL.
      // This ensures you always get the latest profile data, including the new image URL after an upload.
      final uri = Uri.parse(_fetchProfileApiUrl).replace(queryParameters: {
        'user_id': widget.userId.toString(),
        'cache_bust': DateTime.now().millisecondsSinceEpoch.toString(),
      });

      final response = await http.get(uri);

      debugPrint("Profile fetch response body: ${response.body}");

      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body['success'] == true && body['data'] != null) {
          setState(() => _userProfile = UserProfile.fromJson(body['data']));
        } else {
          setState(() => _profileError = body['message'] ?? 'Failed to load profile data.');
        }
      } else {
        setState(() => _profileError = 'Server error: ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) setState(() => _profileError = 'Failed to connect to server: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showImageSourceDialog() async {
    if (_isPickingImage || _isLoading) return;
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Wrap(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Photo Gallery'),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Camera'),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickImage(ImageSource.camera);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // --- This is the new, combined image picking and permission logic ---
  Future<void> _pickImage(ImageSource source) async {
    if (_isPickingImage) return;
    setState(() => _isPickingImage = true);

    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: source, imageQuality: 80);

      if (pickedFile != null) {
        if (kIsWeb) {
          final bytes = await pickedFile.readAsBytes();
          if (mounted) setState(() => _pickedImageBytes = bytes);
        } else {
          if (mounted) setState(() => _pickedImageFile = File(pickedFile.path));
        }
        await _uploadImage(pickedFile); // This triggers the upload
      }
    } catch (e) {
      debugPrint("Image picking failed with an exception: ${e.toString()}");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("An error occurred: ${e.toString()}")),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingImage = false);
      }
    }
  }

  Future<void> _uploadImage(XFile imageFile) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _profileError = null;
    });

    try {
      final request = http.MultipartRequest('POST', Uri.parse(_uploadProfilePictureApiUrl))
        ..fields['user_id'] = widget.userId.toString();

      if (kIsWeb) {
        request.files.add(http.MultipartFile.fromBytes('profile_picture', await imageFile.readAsBytes(), filename: imageFile.name));
      } else {
        request.files.add(await http.MultipartFile.fromPath('profile_picture', imageFile.path, filename: path.basename(imageFile.path)));
      }

      final response = await http.Response.fromStream(await request.send());

      if (!mounted) return;

      final body = jsonDecode(response.body);
      if (response.statusCode == 200 && body['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(body['message'] ?? 'Profile picture updated!')));
        setState(() {
          _pickedImageFile = null; // Clear local preview
          _pickedImageBytes = null;
        });
        await _fetchProfileData(); // CRITICAL: Refresh data to get the new image URL from the server
      } else {
        setState(() => _profileError = body['message'] ?? 'A server error occurred during upload.');
      }
    } catch (e) {
      if (mounted) setState(() => _profileError = 'Failed to upload picture: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- All your build methods (_buildBody, _buildProfileHeader, etc.) can remain the same ---
  // They are well-structured. Below is a copy from your second code for completeness.

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.green[700],
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _userProfile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_profileError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_profileError!, style: const TextStyle(color: Colors.red, fontSize: 16), textAlign: TextAlign.center),
              const SizedBox(height: 20),
              ElevatedButton(onPressed: _fetchProfileData, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    if (_userProfile == null) {
      return const Center(child: Text('No profile data available.'));
    }

    return RefreshIndicator(
      onRefresh: _fetchProfileData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildProfileHeader(),
            const SizedBox(height: 20),
            _buildActionList(),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    return Container(
      padding: const EdgeInsets.all(20.0),
      color: Colors.white,
      child: Column(
        children: [
          GestureDetector(
            onTap: _showImageSourceDialog,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.grey[300],
                  child: ClipOval(child: _buildProfileImage()),
                ),
                // Show a loading indicator over the avatar during upload/picking
                if (_isLoading || _isPickingImage)
                  const Positioned.fill(
                    child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                  )
                else
                  const CircleAvatar(
                    radius: 15,
                    backgroundColor: Colors.green,
                    child: Icon(Icons.edit, size: 16, color: Colors.white),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _userProfile!.fullName,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            _userProfile!.email ?? 'No email set',
            style: TextStyle(color: Colors.grey[600], fontSize: 16),
          ),
          if (_userProfile!.contactNumber?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(
              'Contact: ${_userProfile!.contactNumber!}',
              style: TextStyle(color: Colors.grey[600], fontSize: 16),
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildProfileImage() {
    if (_pickedImageBytes != null) {
      return Image.memory(_pickedImageBytes!, fit: BoxFit.cover, width: 100, height: 100);
    }
    if (_pickedImageFile != null) {
      return Image.file(_pickedImageFile!, fit: BoxFit.cover, width: 100, height: 100);
    }
    if (_userProfile?.profilePictureUrl?.isNotEmpty == true) {
      // *** FIX 3: Ensured the cache-busting URL is here. Your code already had this, which is great!
      final imageUrl = '$_imageBaseUrl${_userProfile!.profilePictureUrl}?v=${DateTime.now().millisecondsSinceEpoch}';
      return Image.network(
        imageUrl,
        fit: BoxFit.cover,
        width: 100,
        height: 100,
        errorBuilder: (context, error, stackTrace) => Icon(Icons.account_circle, size: 100, color: Colors.grey[700]),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(child: CircularProgressIndicator());
        },
      );
    }
    return Icon(Icons.account_circle, size: 100, color: Colors.grey[700]);
  }

  Widget _buildActionList() {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.edit_outlined, color: Colors.grey[700]),
            title: const Text('Edit profile'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: () async {
              if (_userProfile == null) return;
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => EditProfileScreen(userProfile: _userProfile!)),
              );
              if (result == true) {
                await _fetchProfileData();
              }
            },
          ),
          const Divider(height: 0),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.redAccent),
            title: const Text('Log out', style: TextStyle(color: Colors.redAccent)),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: () {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                    (Route<dynamic> route) => false,
              );
            },
          ),
        ],
      ),
    );
  }
}