import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;

class ApiService {

  static const String _baseUrl = 'https://amgcs.mostlysunnytech.com';

  /// Fetches the user profile from the server using the user's ID.
  static Future<Map<String, dynamic>> fetchUserProfile(int userId) async {
    // Correctly points to the new PHP script.
    final String profileUrl = '$_baseUrl/mobile/fetch_user_profile.php?user_id=$userId';

    debugPrint('Fetching profile from: $profileUrl');

    try {
      final response = await http.get(Uri.parse(profileUrl));

      debugPrint('Profile fetch status: ${response.statusCode}');
      debugPrint('Profile fetch response body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseBody = jsonDecode(response.body);

        if (responseBody['success'] == true && responseBody['data'] != null) {
          // --- THIS IS THE CRITICAL FIX ---
          // The PHP script now returns the profile information inside the 'data' key.
          return responseBody['data'];
        } else {
          // The server responded but indicated an error (e.g., user not found).
          throw Exception(responseBody['message'] ?? 'API returned an error');
        }
      } else {
        // The server returned a non-200 status code (e.g., 404 Not Found, 500 Server Error).
        throw Exception('Server error fetching profile: ${response.statusCode}');
      }
    } catch (e) {
      // Catches network errors (no connection) or JSON parsing failures.
      debugPrint('Error in fetchUserProfile: $e');
      throw Exception('Failed to connect to the server. Please check your network connection.');
    }
  }

  /// Logs the user in by sending username and password.
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final String loginUrl = '$_baseUrl/mobile/login.php';

    debugPrint('Attempting login to: $loginUrl');

    try {
      final response = await http.post(
        Uri.parse(loginUrl),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({'username': username, 'password': password}),
      );

      debugPrint('Login status: ${response.statusCode}');
      debugPrint('Login response body: ${response.body}');

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Server error during login: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error in login: $e');
      throw Exception('Failed to connect to the server. Please check your network connection.');
    }
  }
}