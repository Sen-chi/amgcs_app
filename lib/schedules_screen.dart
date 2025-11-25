import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart'; // <-- IMPORTANT: Import the new package

class SchedulesScreen extends StatefulWidget {
  const SchedulesScreen({super.key});

  @override
  _SchedulesScreenState createState() => _SchedulesScreenState();
}

class _SchedulesScreenState extends State<SchedulesScreen> {
  List<dynamic> _schedules = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchSchedules();
  }

  Future<void> _fetchSchedules() async {
    const String serverIp = 'amgcs.mostlysunnytech.com';
    const String url = 'https://$serverIp/api/get_schedules.php';

    try {
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            _schedules = data;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _error = 'Failed to load schedules: ${response.statusCode}';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching schedules: $e');
      if (mounted) {
        setState(() {
          _error = 'Failed to fetch schedules. Please check your connection.';
          _isLoading = false;
        });
      }
    }
  }

  // --- NEW HELPER FUNCTION ---
  // This function takes a 24-hour time string (e.g., "17:00:00")
  // and converts it to a 12-hour AM/PM format (e.g., "5:00 PM").
  String _formatTime(String? time24) {
    if (time24 == null) {
      return 'N/A';
    }
    try {
      // Parse the time string
      final parsedTime = DateFormat("HH:mm:ss").parse(time24);
      // Format it into the desired AM/PM format
      return DateFormat("h:mm a").format(parsedTime);
    } catch (e) {
      // If parsing fails for any reason, return the original string
      return time24;
    }
  }


  // Helper widget to display the status with an icon and color
  Widget _buildStatusWidget(String status) {
    IconData icon;
    Color color;
    String displayText;

    if (status.toLowerCase() == 'completed') {
      icon = Icons.check_circle;
      color = Colors.green;
      displayText = 'Completed';
    } else {
      icon = Icons.hourglass_top_rounded;
      color = Colors.orange;
      displayText = 'Pending';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 4),
        Text(
          displayText,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Collection Schedules'),
        backgroundColor: Colors.green[700],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      )
          : ListView.builder(
        padding: const EdgeInsets.all(8.0),
        itemCount: _schedules.length,
        itemBuilder: (context, index) {
          final schedule = _schedules[index];
          final assistantName = schedule['assistant_name'] ?? '';

          return Card(
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.symmetric(vertical: 6.0),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // --- HEADER with Route and Status ---
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          schedule['route_description'] ?? 'No Description',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      _buildStatusWidget(schedule['status'] ?? 'Pending'),
                    ],
                  ),
                  const Divider(height: 16),
                  // --- DETAILS Section ---
                  _buildDetailRow(Icons.person, 'Driver:', schedule['driver_name'] ?? 'N/A'),
                  if (assistantName != null && assistantName.trim().isNotEmpty)
                    _buildDetailRow(Icons.support, 'Assistant:', assistantName),

                  _buildDetailRow(Icons.calendar_today, 'Date:', schedule['date'] ?? 'N/A'),

                  // --- THIS IS THE MODIFIED LINE ---
                  // It now calls our new _formatTime function for start and end times
                  _buildDetailRow(Icons.access_time_filled, 'Time:', '${_formatTime(schedule['start_time'])} - ${_formatTime(schedule['end_time'])}'),

                  _buildDetailRow(Icons.recycling, 'Waste Type:', schedule['waste_type'] ?? 'N/A'),

                  if (schedule['days'] != null)
                    _buildDetailRow(Icons.date_range, 'Days:', schedule['days']),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Helper widget to format the detail rows for better alignment
  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.grey[600], size: 16),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(color: Colors.grey[800], fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: Colors.grey[800]),
            ),
          ),
        ],
      ),
    );
  }
}