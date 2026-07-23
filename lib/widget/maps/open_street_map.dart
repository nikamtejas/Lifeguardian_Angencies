import 'dart:convert';

import 'package:agencies_app/helper/functions/get_locality.dart';
import 'package:agencies_app/view_model/providers/location_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// Lightweight coordinate pair, kept separate from flutter_map's [LatLng]
/// so callers of [PickedData] don't need to depend on flutter_map directly.
class LatLong {
  final double latitude;
  final double longitude;
  const LatLong(this.latitude, this.longitude);
}

/// Result handed back by the location-pick dialog.
class PickedData {
  final LatLong latLong;
  final String addressName;
  final Map<String, dynamic> address;

  PickedData(this.latLong, this.addressName, this.address);
}

class OpenStreetMap extends ConsumerStatefulWidget {
  const OpenStreetMap({super.key});

  @override
  ConsumerState<OpenStreetMap> createState() => _OpenStreetMapState();
}

class _OpenStreetMapState extends ConsumerState<OpenStreetMap> {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  late LatLng _pickedPoint;
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    final latLng = ref.read(deviceLocationProvider);
    _pickedPoint = LatLng(latLng[0], latLng[1]);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _isSearching = true);
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=json&countrycodes=in&q=${Uri.encodeQueryComponent(query)}',
      );
      final response = await http.get(
        uri,
        headers: {'User-Agent': 'com.lifeguardian.agencies'},
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final results = jsonDecode(response.body) as List;
        setState(() {
          _searchResults = results.cast<Map<String, dynamic>>();
        });
      }
    } catch (error) {
      debugPrint('Location search failed: $error');
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _selectResult(Map<String, dynamic> result) {
    final lat = double.parse(result['lat'] as String);
    final lon = double.parse(result['lon'] as String);
    final point = LatLng(lat, lon);
    setState(() {
      _pickedPoint = point;
      _searchResults = [];
      _searchController.text = result['display_name'] as String? ?? '';
    });
    _mapController.move(point, 15);
  }

  Future<void> _confirmPick() async {
    final addressName = await getLocality(
      lat: _pickedPoint.latitude,
      lng: _pickedPoint.longitude,
    );
    if (!mounted) return;
    Navigator.of(context).pop(
      PickedData(
        LatLong(_pickedPoint.latitude, _pickedPoint.longitude),
        addressName,
        const {},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search for a place',
                border: const OutlineInputBorder(),
                suffixIcon: _isSearching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () => _search(_searchController.text),
                      ),
              ),
              onSubmitted: _search,
            ),
          ),
          if (_searchResults.isNotEmpty)
            SizedBox(
              height: 150,
              child: ListView.builder(
                itemCount: _searchResults.length,
                itemBuilder: (context, index) {
                  final result = _searchResults[index];
                  return ListTile(
                    title: Text(
                      result['display_name'] as String? ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _selectResult(result),
                  );
                },
              ),
            ),
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _pickedPoint,
                initialZoom: 15,
                onTap: (tapPosition, point) {
                  setState(() => _pickedPoint = point);
                },
              ),
              children: [
                // tile.openstreetmap.org blocks distributed apps once
                // traffic is noticeable (see rescue_map_screen.dart for
                // details) — using CartoDB's free, app-permitted tiles.
                TileLayer(
                  urlTemplate:
                      'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.lifeguardian.agencies',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _pickedPoint,
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: const Icon(
                        Icons.location_pin,
                        color: Colors.red,
                        size: 40,
                      ),
                    ),
                  ],
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution(
                      '© OpenStreetMap contributors',
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _confirmPick,
                style: ElevatedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Theme.of(context).colorScheme.tertiary,
                ),
                child: const Text('Pick Location'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
