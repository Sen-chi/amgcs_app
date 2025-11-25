// lib/dashboard_screen.dart
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'services/api_service.dart';
import 'profile_screen.dart';
import 'routes_screen.dart';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'schedules_screen.dart';
import 'notifications_screen.dart'; // Import the new notifications screen

class DashboardScreen extends StatefulWidget {
  final int userId;
  final String? deviceId;
  final String username;

  const DashboardScreen({
    super.key,
    required this.userId,
    this.deviceId,
    required this.username,
  });

  @override
  _DashboardScreenState createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  Map<String, dynamic>? _userProfile;
  bool _isLoadingProfile = true;
  String? _profileError;

  Timer? _sendMyLocationTimer;
  Timer? _checkNotificationsTimer;

  final String _serverIp = 'amgcs.mostlysunnytech.com';
  late final String _apiBaseUrl;
  late final String _appApiUrl;

  Map<String, double> _pieChartData = {};
  List<BarChartGroupData> _barChartData = [];
  bool _isLoadingCharts = true;

  @override
  void initState() {
    super.initState();
    _fetchProfile();

    _apiBaseUrl = 'https://$_serverIp/api';
    _appApiUrl = 'https://$_serverIp/mobile';

    _fetchDashboardData();
    _startCheckingForNotifications();

    if (widget.deviceId != null) {
      _startSendingMyLocation();
    }
  }

  @override
  void dispose() {
    _sendMyLocationTimer?.cancel();
    _checkNotificationsTimer?.cancel();
    super.dispose();
  }

  // --- NOTIFICATION LOGIC ---
  void _startCheckingForNotifications() {
    _checkNotificationsTimer = Timer.periodic(const Duration(seconds: 15), (timer) async {
      if (!mounted) return;
      try {
        final uri = Uri.parse('$_appApiUrl/get_app_notifications.php?userId=${widget.userId}');
        final response = await http.get(uri);
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data['success'] == true && data['notifications'] != null) {
            final List<dynamic> notifications = data['notifications'];
            for (var notification in notifications) {
              if (mounted) {
                ScaffoldMessenger.of(context).removeCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(notification['message']),
                    backgroundColor: Colors.orange[800],
                    duration: const Duration(seconds: 8),
                    action: SnackBarAction(
                      label: 'VIEW',
                      textColor: Colors.white,
                      onPressed: () {
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const SchedulesScreen()));
                      },
                    ),
                  ),
                );
              }
              _markNotificationAsRead(notification['notification_id']);
            }
          }
        }
      } catch (e) {
        debugPrint('Error checking for notifications: $e');
      }
    });
  }

  Future<void> _markNotificationAsRead(int notificationId) async {
    try {
      final uri = Uri.parse('$_appApiUrl/mark_notification_read.php?id=$notificationId');
      await http.get(uri);
    } catch (e) {
      debugPrint('Failed to mark notification as read: $e');
    }
  }

  // --- LOCATION AND DATA FETCHING LOGIC ---
  Future<void> _startSendingMyLocation() async {
    if (widget.deviceId == null) return;
    _sendMyLocationTimer = Timer.periodic(const Duration(seconds: 10), (timer) async {
      final hasPermission = await _handleLocationPermission();
      if (!hasPermission || !mounted) return;
      try {
        Position position = await Geolocator.getCurrentPosition();
        String locationName = await _getLocationName(position.latitude, position.longitude);
        final response = await http.post(
          Uri.parse('$_apiBaseUrl/locations.php'),
          headers: {'Content-Type': 'application/json; charset=UTF-8'},
          body: jsonEncode(<String, dynamic>{
            'deviceId': widget.deviceId, 'latitude': position.latitude, 'longitude': position.longitude, 'locationName': locationName, 'username': widget.username,
          }),
        );
        if (response.statusCode == 200) {
          debugPrint('Location sent successfully from Dashboard for ${widget.deviceId}');
        } else {
          debugPrint('Failed to send location from Dashboard. Status: ${response.statusCode}');
        }
      } catch (e) {
        debugPrint('Error sending location from Dashboard: $e');
      }
    });
  }

  Future<void> _fetchDashboardData() async {
    if (!mounted) return;
    setState(() { _isLoadingCharts = true; });
    try {
      final response = await http.get(Uri.parse('$_appApiUrl/get_dashboard_data.php'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success']) {
          final List<dynamic> pieDataFromServer = data['pieChartData'];
          final Map<String, double> processedPieData = {};
          for (var item in pieDataFromServer) {
            processedPieData[item['waste_type']] = (num.parse(item['count'].toString())).toDouble();
          }
          final List<dynamic> barDataFromServer = data['barChartData'];
          final List<BarChartGroupData> processedBarData = [];
          int index = 0;
          for (var item in barDataFromServer) {
            processedBarData.add(_makeGroupData(index++, (num.parse(item['count'].toString())).toDouble(), "W${item['week_number']}"));
          }
          if (mounted) {
            setState(() {
              _pieChartData = processedPieData; _barChartData = processedBarData; _isLoadingCharts = false;
            });
          }
        } else {
          if (mounted) setState(() => _isLoadingCharts = false);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingCharts = false);
    }
  }

  Future<void> _fetchProfile() async {
    if (!mounted) return;
    setState(() {_isLoadingProfile = true; _profileError = null;});
    try {
      final profileData = await ApiService.fetchUserProfile(widget.userId);
      if (mounted) setState(() {_userProfile = profileData; _isLoadingProfile = false;});
    } catch (e) {
      if (mounted) setState(() {_profileError = 'Failed to fetch profile.'; _isLoadingProfile = false;});
    }
  }

  // --- MISSING HELPER FUNCTIONS (NOW INCLUDED) ---
  void _onItemTapped(int index) {
    if (_selectedIndex != index) {
      setState(() {
        _selectedIndex = index;
      });
    }
  }

  Future<bool> _handleLocationPermission() async {
    bool serviceEnabled;
    LocationPermission permission;
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location services are disabled.')));
      return false;
    }
    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are denied.')));
        return false;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are permanently denied.')));
      return false;
    }
    return true;
  }

  Future<String> _getLocationName(double latitude, double longitude) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        return [place.street, place.subLocality, place.locality, place.country]
            .where((element) => element != null && element.isNotEmpty)
            .join(', ');
      }
      return 'Unknown location';
    } catch (e) {
      debugPrint('Error getting location name: $e');
      return 'Unknown location';
    }
  }

  // --- UI BUILDING CODE ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: null,
      body: _getBodyWidget(),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.green[700],
        onTap: _onItemTapped, // Now defined
      ),
    );
  }

  Widget _getBodyWidget() {
    switch (_selectedIndex) {
      case 0:
        if (_isLoadingProfile) return const Center(child: CircularProgressIndicator());
        if (_profileError != null) return Center(child: Text(_profileError!, style: const TextStyle(color: Colors.red)));
        return _buildDashboardContent(_userProfile);
      case 1:
        return ProfileScreen(userId: widget.userId);
      default:
        return const Center(child: Text('Invalid screen selected'));
    }
  }

  Widget _buildDashboardContent(Map<String, dynamic>? profile) {
    final bool hasTripScheduled = widget.deviceId != null;
    return Column(
      children: <Widget>[
        Container(
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 16, left: 16, right: 16, bottom: 16),
          decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.green[800]!, Colors.green[600]!])),
          child: Row(
            children: <Widget>[
              CircleAvatar(radius: 30, backgroundColor: Colors.white, child: ClipOval(child: Image.asset('assets/images/gso.png', width: 55, height: 55, fit: BoxFit.cover))),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(profile != null ? 'Welcome, ${profile['first_name'] ?? widget.username}' : 'Welcome', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                    Text(profile != null ? '${profile['role'] ?? 'N/A'}' : 'Collector', style: const TextStyle(fontSize: 14, color: Colors.white70)),
                  ],
                ),
              ),
              IconButton(
                  icon: const Icon(Icons.notifications, color: Colors.white, size: 30),
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => NotificationsScreen(userId: widget.userId)));
                  }
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: <Widget>[
                if (!hasTripScheduled)
                  Card(color: Colors.amber[100], child: const Padding(padding: EdgeInsets.all(16.0), child: Text('You do not have a trip scheduled for today.', textAlign: TextAlign.center))),
                if (!hasTripScheduled) const SizedBox(height: 16),
                Row(
                  children: [
                    _buildDashboardItem(label: 'Routes', imageAsset: 'assets/images/route.png', onTap: hasTripScheduled ? () => Navigator.push(context, MaterialPageRoute(builder: (context) => RoutesScreen(deviceId: widget.deviceId!, username: widget.username))) : null),
                    const SizedBox(width: 16),
                    _buildDashboardItem(label: 'Collection Schedule', imageAsset: 'assets/images/img.png', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SchedulesScreen()))),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Weekly Completed Trips', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        _isLoadingCharts
                            ? const Center(child: CircularProgressIndicator())
                            : SizedBox(
                          height: 200,
                          child: BarChart(
                            BarChartData(
                              alignment: BarChartAlignment.spaceAround,
                              barGroups: _barChartData.isNotEmpty ? _barChartData : [_makeGroupData(0, 0, "Empty")],
                              titlesData: FlTitlesData(
                                show: true,
                                bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 30, interval: 1, getTitlesWidget: (double value, TitleMeta meta) {
                                  if (value.toInt() < 0 || value.toInt() >= _barChartData.length) return const SizedBox.shrink();
                                  return Text("W${value.toInt()+1}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14));
                                })),
                                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        const Text('Waste Type Collection', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        _isLoadingCharts
                            ? const Center(child: CircularProgressIndicator())
                            : SizedBox(
                          height: 200,
                          child: PieChart(PieChartData(sections: _buildPieChartSections(), sectionsSpace: 2, centerSpaceRadius: 40)),
                        ),
                        const SizedBox(height: 16),
                        Wrap(alignment: WrapAlignment.center, spacing: 16.0, runSpacing: 8.0, children: _buildPieChartLegends()),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDashboardItem({required String imageAsset, required String label, required VoidCallback? onTap}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.5 : 1.0,
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Image.asset(imageAsset, height: 48, width: 48),
                const SizedBox(height: 12),
                Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  BarChartGroupData _makeGroupData(int x, double y, String title) {
    return BarChartGroupData(x: x, barRods: [BarChartRodData(toY: y, color: Colors.green, width: 22, borderRadius: BorderRadius.circular(4))]);
  }

  List<PieChartSectionData> _buildPieChartSections() {
    if (_pieChartData.isEmpty) { return [PieChartSectionData(color: Colors.grey, value: 1, title: 'No Data', radius: 50)]; }
    final List<Color> colors = [Colors.green, Colors.red, Colors.blue, Colors.orange, Colors.purple];
    int colorIndex = 0;
    double total = _pieChartData.values.reduce((a, b) => a + b);
    if (total == 0) total = 1;

    return _pieChartData.entries.map((entry) {
      final color = colors[colorIndex++ % colors.length];
      return PieChartSectionData(
        color: color, value: entry.value, title: '${(entry.value / total * 100).toStringAsFixed(0)}%', radius: 60, titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
      );
    }).toList();
  }

  List<Widget> _buildPieChartLegends() {
    if (_pieChartData.isEmpty) { return [const Text("No waste collection data available.")]; }
    final List<Color> colors = [Colors.green, Colors.red, Colors.blue, Colors.orange, Colors.purple];
    int colorIndex = 0;
    return _pieChartData.keys.map((wasteType) {
      final color = colors[colorIndex++ % colors.length];
      return _Legend(color: color, text: wasteType);
    }).toList();
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 16, height: 16, color: color),
      const SizedBox(width: 4),
      Text(text),
    ]);
  }
}