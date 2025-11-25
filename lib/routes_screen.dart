// lib/routes_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:geolocator/geolocator.dart';

class RoutesScreen extends StatefulWidget {
  final String deviceId;
  final String username;

  const RoutesScreen({super.key, required this.deviceId, required this.username});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  final MapController _mapController = MapController();
  List<Marker> _garbageTruckMarkers = [];
  final Map<String, List<LatLng>> _truckTrails = {};

  Timer? _fetchLocationsTimer;

  LatLng _myCurrentLocation = const LatLng(14.5995, 120.9842); // Default to Manila

  final String _serverIp = 'amgcs.mostlysunnytech.com';
  late final String _apiBaseUrl;

  @override
  void initState() {
    super.initState();
    _apiBaseUrl = 'https://$_serverIp/api';
    _initializeAndCenterMap();
    _fetchAndSetAllLocations();
    // Refresh every 10 seconds
    _fetchLocationsTimer = Timer.periodic(const Duration(seconds: 10), (timer) => _fetchAndSetAllLocations());
  }

  @override
  void dispose() {
    _fetchLocationsTimer?.cancel();
    super.dispose();
  }

  Future<void> _initializeAndCenterMap() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint("Location services are disabled.");
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        debugPrint("Location permissions are denied.");
        return;
      }

      Position position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _myCurrentLocation = LatLng(position.latitude, position.longitude);
        _mapController.move(_myCurrentLocation, 15.0);
      });
    } catch (e) {
      debugPrint("Could not get initial location for map centering: $e");
    }
  }

  Future<void> _fetchAndSetAllLocations() async {
    try {
      final response = await http.get(Uri.parse('$_apiBaseUrl/locations.php'));
      if (!mounted) return;

      if (response.statusCode != 200) {
        debugPrint('Failed to fetch locations. Status: ${response.statusCode}');
        return;
      }

      final List<dynamic> locationsData = json.decode(response.body);
      List<Marker> newMarkers = [];

      for (var loc in locationsData) {
        if (loc['deviceId'] == null || loc['latitude'] == null || loc['longitude'] == null) continue;

        final String deviceId = loc['deviceId'].toString();
        final double latitude = double.parse(loc['latitude'].toString());
        final double longitude = double.parse(loc['longitude'].toString());
        final LatLng newPoint = LatLng(latitude, longitude);
        final DateTime timestamp = DateTime.parse(loc['timestamp']);
        final String locationName = loc['locationName'] ?? 'N/A';
        final String username = loc['username'] ?? 'N/A';
        final String? assistant = loc['assistant'];

        // Safely parse schedule info
        final Map<String, dynamic>? scheduleInfo = loc['schedule'] != null ? Map<String, dynamic>.from(loc['schedule']) : null;

        if (scheduleInfo != null) {
          debugPrint("📌 scheduleInfo FOUND for device: ${loc['deviceId']}");
        }

        // Update trails
        if (_truckTrails.containsKey(deviceId)) {
          if (_truckTrails[deviceId]!.isEmpty || _truckTrails[deviceId]!.last != newPoint) {
            _truckTrails[deviceId]!.add(newPoint);
          }
        } else {
          _truckTrails[deviceId] = [newPoint];
        }

        newMarkers.add(
          Marker(
            width: 80.0,
            height: 80.0,
            point: newPoint,
            child: GestureDetector(
              onTap: () {
                _showTruckInfoBottomSheet(context, deviceId, latitude, longitude, timestamp, locationName, username, assistant, scheduleInfo);
              },
              child: Column(
                children: [
                  Icon(
                    Icons.local_shipping,
                    color: deviceId == widget.deviceId ? Colors.red : Colors.blue,
                    size: 40.0,
                  ),
                  Text(
                    deviceId,
                    style: const TextStyle(fontSize: 10, color: Colors.black, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _garbageTruckMarkers = newMarkers;
      });
    } catch (e) {
      debugPrint('Error fetching locations: $e');
    }
  }

  void _showTruckInfoBottomSheet(BuildContext context, String deviceId, double lat, double lng, DateTime timestamp, String locationName, String username, String? assistant, Map<String, dynamic>? scheduleInfo) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Truck: $deviceId', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const Divider(height: 20),
                Text('Driver: $username', style: const TextStyle(fontSize: 16)),
                if (assistant != null && assistant.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text('Assistant: $assistant', style: const TextStyle(fontSize: 16)),
                  ),
                const SizedBox(height: 12),
                Text('Location: $locationName'),
                const SizedBox(height: 8),
                Text('Coordinates: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}'),
                const SizedBox(height: 8),
                Text('Last Update: ${timestamp.toLocal().toString().split('.')[0]}'),
                const SizedBox(height: 20),

                if (scheduleInfo != null) ...[
                  const Text('Schedule Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('Route: ${scheduleInfo['route_description'] ?? 'N/A'}'),
                  Text('Days: ${scheduleInfo['days'] ?? 'N/A'}'),
                  Text('Time: ${scheduleInfo['start_time'] ?? ''} - ${scheduleInfo['end_time'] ?? ''}'),
                  Text('Waste Type: ${scheduleInfo['waste_type'] ?? 'N/A'}'),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        // 1. Get ID safely
                        print("DEBUG: Full Schedule Info: $scheduleInfo");
                        print("DEBUG: Trying to extract schedule_id: ${scheduleInfo['schedule_id']}");
                        final scheduleId = scheduleInfo['schedule_id'];

                        if (scheduleId == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Error: Schedule ID is missing')),
                          );
                          return;
                        }

                        final url = Uri.parse("https://amgcs.mostlysunnytech.com/api/complete_schedule.php");

                        try {
                          // 2. Send POST request as JSON
                          final response = await http.post(
                            url,
                            headers: {"Content-Type": "application/json"}, // REQUIRED for PHP json_decode
                            body: jsonEncode({
                              'schedule_id': scheduleId.toString(),
                            }),
                          );

                          if (response.statusCode == 200) {
                            final result = jsonDecode(response.body);

                            // 3. Check the logical status returned by PHP
                            if (result['status'] == 'success') {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(result['message'])),
                              );
                              Navigator.pop(context); // Close the bottom sheet on success
                            } else {
                              // API returned an error message (e.g., "Already completed")
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(result['message'] ?? "Operation failed")),
                              );
                            }
                          } else {
                            print("Server Error: ${response.body}");
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Server error: ${response.statusCode}")),
                            );
                          }
                        } catch (e) {
                          print("Request failed: $e");
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Connection failed")),
                          );
                        }
                      },
                      child: const Text('Complete Schedule'),
                    ),
                  ),

                ] else ...[
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        'No schedule assigned for today.',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontStyle: FontStyle.italic),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[300],
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Garbage Truck Routes'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
      ),
      body: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _myCurrentLocation,
          initialZoom: 13.0,
        ),
        children: [
          TileLayer(
            urlTemplate: "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
            subdomains: const ['a', 'b', 'c'],
          ),
          PolylineLayer(
            polylines: _truckTrails.entries.map((entry) {
              return Polyline(
                points: entry.value,
                strokeWidth: 4.0,
                color: Colors.purple.withAlpha(179),
              );
            }).toList(),
          ),
          MarkerLayer(
            markers: _garbageTruckMarkers,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _initializeAndCenterMap,
        backgroundColor: Colors.green,
        child: const Icon(Icons.my_location, color: Colors.white),
      ),
    );
  }
}