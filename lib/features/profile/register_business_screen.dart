import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import '../../core/app_theme.dart';
import '../../core/geoapify_config.dart';

class RegisterBusinessScreen extends StatefulWidget {
  const RegisterBusinessScreen({super.key});

  @override
  State<RegisterBusinessScreen> createState() => _RegisterBusinessScreenState();
}

class _RegisterBusinessScreenState extends State<RegisterBusinessScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final MapController _mapController = MapController();

  final _nameController = TextEditingController();
  final _categoryController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  final _addressSearchController = TextEditingController();

  bool _isSaving = false;
  bool _isLocating = false;
  bool _isSearching = false;
  List<dynamic> _searchResults = [];
  LatLng _selectedLocation = const LatLng(-6.7924, 39.2026); // Default to Dar es Salaam

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _addressSearchController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      
      final position = await Geolocator.getCurrentPosition();
      setState(() {
        _selectedLocation = LatLng(position.latitude, position.longitude);
        _latController.text = position.latitude.toString();
        _lngController.text = position.longitude.toString();
        _isLocating = false;
      });

      _mapController.move(_selectedLocation, 15.0);
      _reverseGeocode(position.latitude, position.longitude);
    } catch (e) {
      debugPrint('Error getting location: $e');
      setState(() => _isLocating = false);
    }
  }

  Future<void> _reverseGeocode(double lat, double lng) async {
    try {
      final url = GeoapifyConfig.getReverseGeocodingUrl(lat, lng);
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['features'] != null && data['features'].isNotEmpty) {
          final address = data['features'][0]['properties']['formatted'];
          setState(() {
            _locationController.text = address;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _searchAddress(String text) async {
    if (text.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() => _isSearching = true);
    try {
      final url = GeoapifyConfig.getGeocodingUrl(text);
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _searchResults = data['features'];
          _isSearching = false;
        });
      }
    } catch (_) {
      setState(() => _isSearching = false);
    }
  }

  void _selectSearchResult(dynamic feature) {
    final coords = feature['geometry']['coordinates'];
    final address = feature['properties']['formatted'];
    setState(() {
      _selectedLocation = LatLng(coords[1].toDouble(), coords[0].toDouble());
      _latController.text = coords[1].toString();
      _lngController.text = coords[0].toString();
      _locationController.text = address;
      _searchResults = [];
      _addressSearchController.clear();
    });
    _mapController.move(_selectedLocation, 15.0);
    FocusScope.of(context).unfocus();
  }

  Future<void> _registerBusiness() async {
    if (!_formKey.currentState!.validate()) return;
    if (_latController.text.isEmpty || _lngController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please set shop location on the map'), backgroundColor: AppTheme.primary),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('Login required');

      final businessData = {
        'user_id': user.id,
        'name': _nameController.text.trim(),
        'category': _categoryController.text.trim(),
        'description': _descriptionController.text.trim(),
        'location': _locationController.text.trim(),
        'latitude': double.tryParse(_latController.text),
        'longitude': double.tryParse(_lngController.text),
        'logo_url': 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=200', // Default logo
      };

      debugPrint('--- [REGISTER] INSERTING DATA: $businessData');

      final businessResponse = await _supabase.from('businesses').insert(businessData).select().single();
      final newBusinessId = businessResponse['id'].toString();

      // Also create a default location in business_locations
      await _supabase.from('business_locations').insert({
        'business_id': newBusinessId,
        'name': 'Main Branch',
        'address': _locationController.text.trim(),
        'latitude': double.tryParse(_latController.text),
        'longitude': double.tryParse(_lngController.text),
        'is_default': true,
      });

      if (mounted) {
        debugPrint('--- [REGISTER] SUCCESS! ID: $newBusinessId');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Shop registered! Coords: ${_latController.text}, ${_lngController.text}'), 
            backgroundColor: Colors.green
          )
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error registering: $e'), backgroundColor: AppTheme.primary));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('Register Shop', style: TextStyle(fontWeight: FontWeight.w900)),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Shop Name *'),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(hintText: 'e.g. Escondido Grill', filled: true, fillColor: Color(0xFFF8F9FA)),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 20),
              
              _label('Category *'),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(hintText: 'e.g. Restaurant, Electronics', filled: true, fillColor: Color(0xFFF8F9FA)),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 20),
              
              _label('Description'),
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Tell us about your shop...', filled: true, fillColor: Color(0xFFF8F9FA)),
              ),
              const SizedBox(height: 32),
              
              const Text('Set Shop Location', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              const Text('Drag the map or search to pinpoint your shop', style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 16),
              
              // Address Search
              TextField(
                controller: _addressSearchController,
                onChanged: _searchAddress,
                decoration: InputDecoration(
                  hintText: 'Search address...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _isSearching ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))) : null,
                  filled: true,
                  fillColor: const Color(0xFFF8F9FA),
                ),
              ),
              
              if (_searchResults.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final feature = _searchResults[index];
                      return ListTile(
                        title: Text(feature['properties']['formatted'], style: const TextStyle(fontSize: 13)),
                        onTap: () => _selectSearchResult(feature),
                      );
                    },
                  ),
                ),
              
              const SizedBox(height: 16),
              
              // The Map Picker
              Container(
                height: 300,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _selectedLocation,
                          initialZoom: 14.0,
                          onTap: (tapPosition, point) {
                            setState(() {
                              _selectedLocation = point;
                              _latController.text = point.latitude.toString();
                              _lngController.text = point.longitude.toString();
                            });
                            _reverseGeocode(point.latitude, point.longitude);
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: GeoapifyConfig.getTileUrl('osm-carto'),
                            userAgentPackageName: 'com.example.victory',
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _selectedLocation,
                                width: 50,
                                height: 50,
                                child: const Icon(Icons.location_on_rounded, color: AppTheme.primary, size: 40),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: FloatingActionButton.small(
                          heroTag: 'loc_btn',
                          onPressed: _getCurrentLocation,
                          backgroundColor: Colors.white,
                          child: _isLocating 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) 
                            : const Icon(Icons.my_location_rounded, color: AppTheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              
              const SizedBox(height: 24),
              _label('Display Address *'),
              TextFormField(
                controller: _locationController,
                decoration: const InputDecoration(filled: true, fillColor: Color(0xFFF8F9FA), hintText: 'e.g. Kawe Beach, Dar es Salaam'),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Latitude'),
                        TextFormField(
                          controller: _latController,
                          readOnly: true,
                          decoration: const InputDecoration(filled: true, fillColor: Color(0xFFF1F3F5), hintText: '-6.74'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Longitude'),
                        TextFormField(
                          controller: _lngController,
                          readOnly: true,
                          decoration: const InputDecoration(filled: true, fillColor: Color(0xFFF1F3F5), hintText: '39.24'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 48),
              ElevatedButton(
                onPressed: _isSaving ? null : _registerBusiness,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: _isSaving 
                  ? const CircularProgressIndicator(color: Colors.white) 
                  : const Text('Register Shop', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.grey)),
    );
  }
}
