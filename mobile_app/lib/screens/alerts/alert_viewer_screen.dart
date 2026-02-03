import 'dart:async';
import 'dart:convert'; // For decoding API response
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart'; // For Guardian location
import 'package:flutter_polyline_points/flutter_polyline_points.dart'; // For Route decoding
import 'package:http/http.dart' as http; // For API calls

class AlertViewerScreen extends StatefulWidget {
  final String userId; // Victim ID
  final String alertId; // Alert ID

  const AlertViewerScreen({
    super.key,
    required this.userId,
    required this.alertId,
  });

  @override
  State<AlertViewerScreen> createState() => _AlertViewerScreenState();
}

class _AlertViewerScreenState extends State<AlertViewerScreen> {
  final Completer<GoogleMapController> _mapController = Completer();

  // -- Alert Data --
  Map<String, dynamic>? _alertData;
  String? _alerterName;
  String? _alerterPhone;

  // -- Navigation State --
  LatLng? _guardianLocation; // Origin (My location)
  LatLng? _victimLocation; // Destination (Static alert location)

  // -- Map Elements --
  // We use a Set to hold both markers
  final Set<Marker> _markers = {};
  // We use a Set to hold the route line
  final Set<Polyline> _polylines = {};

  // -- Route Info --
  String? _distanceText; // e.g. "2.4 km"
  String? _durationText; // e.g. "6 mins"
  bool _isApiLoading = false;

  // -- Location Stream --
  StreamSubscription<Position>? _positionStream;

  // -- Map Style --
  MapType _currentMapType = MapType.normal;

  // ⚠️ REPLACE THIS with your API Key that has 'Directions API' enabled
  final String _googleApiKey = "AIzaSyANUUFAy4IBinx-7bPGPeiL2O-rdUuKFFQ";

  @override
  void initState() {
    super.initState();
    _fetchAlerterInfo();
    _startGuardianLocationTracking();
  }

  @override
  void dispose() {
    _positionStream?.cancel(); // Clean up location stream
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // STEP 1: Guardian Live Location
  // ---------------------------------------------------------------------------
  Future<void> _startGuardianLocationTracking() async {
    // 1. Check/Request Permissions
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    if (permission == LocationPermission.deniedForever) return;

    // 2. Get Initial Location
    try {
      Position pos = await Geolocator.getCurrentPosition();
      _updateGuardianPosition(LatLng(pos.latitude, pos.longitude));
    } catch (e) {
      debugPrint("Error getting initial location: $e");
    }

    // 3. Track Updates (Throttled to save battery/API calls)
    // We only update if move > 20 meters
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 20,
    );

    _positionStream =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          (Position position) {
            _updateGuardianPosition(
              LatLng(position.latitude, position.longitude),
            );
          },
        );
  }

  void _updateGuardianPosition(LatLng pos) {
    if (!mounted) return;
    setState(() {
      _guardianLocation = pos;
    });

    // If we have both locations, update the route
    if (_victimLocation != null) {
      _fetchRoute();
      _updateMapElements();
    }
  }

  // ---------------------------------------------------------------------------
  // STEP 2 & 3: Directions API & Parsing
  // ---------------------------------------------------------------------------
  Future<void> _fetchRoute() async {
    if (_guardianLocation == null || _victimLocation == null) return;

    // Debounce: Don't call if already loading
    if (_isApiLoading) return;

    setState(() => _isApiLoading = true);

    try {
      // Build the API URL
      final String url =
          "https://maps.googleapis.com/maps/api/directions/json?"
          "origin=${_guardianLocation!.latitude},${_guardianLocation!.longitude}&"
          "destination=${_victimLocation!.latitude},${_victimLocation!.longitude}&"
          "mode=driving&"
          "key=$_googleApiKey";

      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);

        if (json['status'] == 'OK' && (json['routes'] as List).isNotEmpty) {
          final route = json['routes'][0];
          final leg = route['legs'][0];

          // Extract encoded polyline
          final String encodedPoints = route['overview_polyline']['points'];

          // Extract Distance & ETA
          final String dist = leg['distance']['text'];
          final String dur = leg['duration']['text'];

          // STEP 4: Decode Polyline
          PolylinePoints polylinePoints = PolylinePoints();
          List<PointLatLng> decodedPoints = polylinePoints.decodePolyline(
            encodedPoints,
          );

          List<LatLng> routeCoords = decodedPoints
              .map((point) => LatLng(point.latitude, point.longitude))
              .toList();

          if (mounted) {
            setState(() {
              _distanceText = dist;
              _durationText = dur;

              // Create the Polyline object
              _polylines.clear();
              _polylines.add(
                Polyline(
                  polylineId: const PolylineId("route"),
                  points: routeCoords,
                  color: Colors.blue,
                  width: 5,
                  jointType: JointType.round,
                ),
              );
            });
          }
        }
      } else {
        debugPrint("Directions API Failed: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("Error fetching route: $e");
    } finally {
      if (mounted) setState(() => _isApiLoading = false);
    }
  }

  // ---------------------------------------------------------------------------
  // STEP 5: Map Rendering Helpers
  // ---------------------------------------------------------------------------
  void _updateMapElements() {
    _markers.clear();

    // 1. Guardian Marker (Blue)
    if (_guardianLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('guardian'),
          position: _guardianLocation!,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: "My Location"),
          zIndex: 2,
        ),
      );
    }

    // 2. Victim Marker (Red - Main Alert)
    if (_victimLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('victim'),
          position: _victimLocation!,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(
            title: _alerterName ?? 'Victim',
            snippet: 'Alert Location',
          ),
          zIndex: 2,
        ),
      );
    }
    // Note: _polylines is updated in _fetchRoute
  }

  // --- Existing Helper Methods (Preserved) ---
  Stream<DocumentSnapshot> _getAlertStream() {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(widget.userId)
        .collection('alerts')
        .doc(widget.alertId)
        .snapshots();
  }

  Future<void> _fetchAlerterInfo() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get();
      if (doc.exists && mounted) {
        setState(() {
          _alerterName = doc.data()?['name'] ?? 'Unknown User';
          _alerterPhone = doc.data()?['phone'];
        });
      }
    } catch (e) {
      print('Error fetching alerter info: $e');
    }
  }

  String _formatTimestamp(Timestamp ts) {
    try {
      return DateFormat('MMM d, h:mm a').format(ts.toDate());
    } catch (e) {
      return 'just now';
    }
  }

  Future<void> _launchDialer(String? phoneNumber) async {
    if (phoneNumber == null) return;
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      print('Could not launch dialer');
    }
  }

  void _showMapStyleDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Change Map Style', textAlign: TextAlign.center),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildMapTypeOption('Street', MapType.normal, Icons.map),
              _buildMapTypeOption(
                'Satellite',
                MapType.hybrid,
                Icons.satellite_alt,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMapTypeOption(String label, MapType type, IconData icon) {
    final isSelected = _currentMapType == type;
    return GestureDetector(
      onTap: () {
        setState(() {
          _currentMapType = type;
        });
        Navigator.pop(context);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 60,
            width: 60,
            decoration: BoxDecoration(
              color: isSelected ? Colors.green[100] : Colors.grey[200],
              border: isSelected
                  ? Border.all(color: Colors.green, width: 2)
                  : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: isSelected ? Colors.green : Colors.grey[600],
              size: 30,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? Colors.green : Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Alert from ${_alerterName ?? '...'}'),
        backgroundColor: Colors.red[700],
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _getAlertStream(),
        builder: (context, AsyncSnapshot<DocumentSnapshot> snapshot) {
          // Error / Loading States
          if (snapshot.hasError)
            return const Center(child: Text('Error loading data.'));
          if (snapshot.connectionState == ConnectionState.waiting) {
            // Don't block UI if we already have data (prevents flicker)
            if (_alertData == null)
              return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || !snapshot.data!.exists)
            return const Center(child: Text('Alert ended.'));

          // Parse Victim Data
          _alertData = snapshot.data!.data() as Map<String, dynamic>;
          final double latitude = _alertData!['latitude'];
          final double longitude = _alertData!['longitude'];
          final Timestamp timestamp = _alertData!['timestamp'];

          // Update Victim Location Logic
          final LatLng newVictimLoc = LatLng(latitude, longitude);
          if (_victimLocation != newVictimLoc) {
            _victimLocation = newVictimLoc;
            // Update logic: Trigger route if guardian loc is known
            if (_guardianLocation != null) _fetchRoute();
            _updateMapElements();
          }

          // Initial Camera logic
          if (!_mapController.isCompleted) {
            // We can animate to fit both bounds here if needed
          }

          return Column(
            children: [
              Expanded(
                flex: 3,
                child: Stack(
                  children: [
                    // --- MAP WIDGET ---
                    GoogleMap(
                      mapType: _currentMapType,
                      initialCameraPosition: CameraPosition(
                        target: _victimLocation!,
                        zoom: 14,
                      ),
                      markers: _markers, // Shows both markers
                      polylines: _polylines, // Shows route line
                      onMapCreated: (GoogleMapController controller) {
                        if (!_mapController.isCompleted) {
                          _mapController.complete(controller);
                        }
                      },
                      myLocationEnabled: true,
                      myLocationButtonEnabled: false,
                    ),

                    // --- STEP 6: UI Enhancement (Floating Info Card) ---
                    if (_distanceText != null && _durationText != null)
                      Positioned(
                        top: 16,
                        left: 16,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 8),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.directions_car,
                                color: Colors.blue,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                "$_distanceText",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 16),
                              const Icon(
                                Icons.timer,
                                color: Colors.orange,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                "$_durationText",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // --- Map Style Toggle Button (Preserved) ---
                    Positioned(
                      top: 16,
                      right: 16,
                      child: FloatingActionButton.small(
                        heroTag: "styleBtn",
                        backgroundColor: Colors.white,
                        onPressed: _showMapStyleDialog,
                        child: const Icon(
                          Icons.layers_outlined,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // --- Existing Bottom Info Panel (Preserved) ---
              Expanded(
                flex: 2,
                child: Container(
                  padding: const EdgeInsets.all(20.0),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(30),
                      topRight: Radius.circular(30),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 10,
                        offset: Offset(0, -5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Info Row
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Colors.red[50],
                            radius: 24,
                            child: Text(
                              _alerterName != null && _alerterName!.isNotEmpty
                                  ? _alerterName![0]
                                  : '?',
                              style: const TextStyle(
                                fontSize: 20,
                                color: Colors.red,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _alerterName ?? 'Unknown',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                _formatTimestamp(timestamp),
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          const Chip(
                            label: Text("SOS"),
                            backgroundColor: Colors.red,
                            labelStyle: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                      const Spacer(),
                      // Action Buttons Row
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.call),
                              label: const Text('Call'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onPressed: () => _launchDialer(_alerterPhone),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.shield),
                              label: const Text('Police'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onPressed: () => _launchDialer('15'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
