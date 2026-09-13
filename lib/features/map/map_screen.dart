import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import '../../core/app_theme.dart';
import '../../core/geoapify_config.dart';
import '../../models/business.dart';
import '../../models/product.dart';
import '../discover/product_detail_screen.dart';
import '../profile/business_profile_screen.dart';
import '../profile/register_business_screen.dart';

class MapScreen extends StatefulWidget {
  final Business? targetBusiness;
  const MapScreen({super.key, this.targetBusiness});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final _supabase = Supabase.instance.client;
  
  // Real Location Data
  Position? _currentPosition;
  String? _currentAddress;
  StreamSubscription<Position>? _locationSubscription;
  
  // Data
  List<Product> _allProducts = [];
  List<Product> _filteredProducts = [];
  List<Marker> _groupedMarkers = [];
  String _selectedCategory = 'All';
  bool _isLoading = true;
  
  // Routing Data
  List<LatLng> _routePoints = [];
  bool _isLocating = false;
  bool _isRouting = false;
  String? _distanceToSelected;
  String? _timeToSelected;
  Product? _selectedProduct; // The product representing the selected marker
  bool _navigationActive = false;

  // Search Data
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<dynamic> _externalSearchResults = [];
  bool _isSearching = false;
  
  // UI State
  String _currentStyle = 'osm-carto'; 
  final DraggableScrollableController _sheetController = DraggableScrollableController();
  final GlobalKey _sheetKey = GlobalKey();
  late final RealtimeChannel _productsChannel;

  @override
  void initState() {
    super.initState();
    _initMap();
    _setupRealtime();
  }

  void _setupRealtime() {
    _productsChannel = _supabase.channel('public:products:map').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      callback: (payload) {
        if (mounted) {
          _fetchMapData();
        }
      },
    )..subscribe();
  }

  @override
  void dispose() {
    _locationSubscription?.cancel();
    _debounce?.cancel();
    _supabase.removeChannel(_productsChannel);
    _searchController.dispose();
    _sheetController.dispose();
    super.dispose();
  }

  Future<void> _initMap() async {
    await _checkLocationPermission();
    await _fetchMapData();
    
    if (widget.targetBusiness != null && widget.targetBusiness!.latitude != null) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          final p = _allProducts.firstWhere(
            (element) => element.businessId == widget.targetBusiness!.id,
            orElse: () => _allProducts.first,
          );
          _selectProduct(p);
        }
      });
    }
  }

  // --- LOCATION LOGIC ---

  Future<void> _checkLocationPermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showError('Location services are disabled. Please enable GPS.');
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _showError('Location permission denied.');
        return;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      _showError('Location permissions are permanently denied.');
      return;
    }

    await _startLocationTracking();
  }

  Future<void> _startLocationTracking() async {
    _locationSubscription?.cancel();
    
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      
      if (mounted) {
        setState(() {
          _currentPosition = pos;
          _sortProductsByDistance();
        });
        if (widget.targetBusiness == null) _moveToCurrentLocation();
        _updateCurrentAddress(pos.latitude, pos.longitude);
      }
    } catch (e) {
      debugPrint('Initial position error: $e');
    }

    _locationSubscription = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((Position position) {
      if (mounted) {
        setState(() {
          _currentPosition = position;
          if (!_navigationActive) _sortProductsByDistance();
        });
        _updateCurrentAddress(position.latitude, position.longitude);
      }
    });
  }

  Future<void> _updateCurrentAddress(double lat, double lng) async {
    try {
      final url = GeoapifyConfig.getReverseGeocodingUrl(lat, lng);
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['features'] != null && data['features'].isNotEmpty) {
          final address = data['features'][0]['properties']['formatted'];
          if (mounted) {
            setState(() => _currentAddress = address);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _moveToCurrentLocation() async {
    if (_currentPosition != null) {
      _mapController.move(
        LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
        15.0,
      );
    } else {
      await _checkLocationPermission();
    }
  }

  // --- DATA LOGIC ---

  Future<void> _fetchMapData() async {
    setState(() => _isLoading = true);
    try {
      final response = await _supabase
          .from('products')
          .select('*')
          .not('latitude', 'is', null)
          .not('longitude', 'is', null);

      if (mounted) {
        setState(() {
          _allProducts = (response as List).map((p) => Product.fromMap(p)).toList();
          _applyFilters();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching map data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        _showError('Unable to load nearby businesses.');
      }
    }
  }

  void _applyFilters() {
    String query = _searchController.text.toLowerCase();
    
    _filteredProducts = _allProducts.where((p) {
      bool matchesCategory = _selectedCategory == 'All' || 
                             p.category.toLowerCase() == _selectedCategory.toLowerCase();
      
      bool matchesSearch = query.isEmpty || 
                           p.name.toLowerCase().contains(query) ||
                           p.businessName.toLowerCase().contains(query) ||
                           p.category.toLowerCase().contains(query) ||
                           p.location.toLowerCase().contains(query);
      
      return matchesCategory && matchesSearch;
    }).toList();

    _sortProductsByDistance();
    _refreshMarkers();
  }

  void _refreshMarkers() {
    final Map<String, Product> businessLocationMap = {};
    for (var p in _filteredProducts) {
      if (p.latitude != null && p.longitude != null) {
        String key = '${p.latitude}_${p.longitude}';
        if (!businessLocationMap.containsKey(key)) {
          businessLocationMap[key] = p;
        }
      }
    }

    _groupedMarkers = businessLocationMap.values.map((p) => Marker(
      point: LatLng(p.latitude!, p.longitude!),
      width: 60,
      height: 60,
      child: GestureDetector(
        onTap: () => _selectProduct(p),
        child: _BusinessMarker(
          imageUrl: p.imageUrl,
          isSelected: _selectedProduct?.id == p.id,
        ),
      ),
    )).toList();
  }

  void _sortProductsByDistance() {
    if (_currentPosition == null || _filteredProducts.isEmpty) return;
    _filteredProducts.sort((a, b) {
      double distanceA = Geolocator.distanceBetween(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        a.latitude!,
        a.longitude!,
      );
      double distanceB = Geolocator.distanceBetween(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        b.latitude!,
        b.longitude!,
      );
      return distanceA.compareTo(distanceB);
    });
  }

  String _getDistanceString(Product p) {
    if (_currentPosition == null || p.latitude == null) return '';
    double distance = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      p.latitude!,
      p.longitude!,
    );
    if (distance < 1000) {
      return '${distance.toStringAsFixed(0)}m';
    } else {
      return '${(distance / 1000).toStringAsFixed(1)}km';
    }
  }

  // --- SEARCH LOGIC ---

  Future<void> _search(String query) async {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      setState(() {
        _applyFilters();
      });

      if (query.isEmpty) {
        setState(() {
          _externalSearchResults = [];
          _isSearching = false;
        });
        return;
      }

      setState(() => _isSearching = true);

      try {
        final url = GeoapifyConfig.getGeocodingUrl(query);
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          setState(() {
            _externalSearchResults = data['features'];
          });
        }
      } catch (e) {
        debugPrint('Search error: $e');
      } finally {
        if (mounted) setState(() => _isSearching = false);
      }
    });
  }

  void _onExternalResultTapped(dynamic feature) {
    final coords = feature['geometry']['coordinates'];
    final lng = coords[0].toDouble();
    final lat = coords[1].toDouble();

    _moveToLatLng(lat, lng);

    setState(() {
      _externalSearchResults = [];
      _searchController.text = feature['properties']['formatted'] ?? '';
    });
    FocusScope.of(context).unfocus();
  }

  // --- ROUTING & NAVIGATION ---

  Future<void> _startNavigation(Product product) async {
    if (product.latitude == null || product.longitude == null) {
      _showError('Location unavailable.');
      return;
    }
    
    if (_currentPosition == null) {
      await _checkLocationPermission();
      if (_currentPosition == null) return;
    }

    setState(() {
      _isRouting = true;
      _routePoints = [];
      _selectedProduct = product;
    });

    try {
      final url = GeoapifyConfig.getRoutingUrl(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        product.latitude!,
        product.longitude!,
      );
      
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['features'] != null && data['features'].isNotEmpty) {
          final feature = data['features'][0];
          final geometry = feature['geometry']['coordinates'][0];
          final properties = feature['properties'];
          
          setState(() {
            _routePoints = (geometry as List).map((c) => LatLng(c[1].toDouble(), c[0].toDouble())).toList();
            _distanceToSelected = (properties['distance'] / 1000).toStringAsFixed(1) + ' km';
            
            int minutes = (properties['time'] / 60).round();
            if (minutes < 60) {
              _timeToSelected = '$minutes min';
            } else {
              _timeToSelected = '${minutes ~/ 60} hr ${minutes % 60} min';
            }
            
            _navigationActive = true;
            _isRouting = false;
          });

          final bounds = LatLngBounds.fromPoints([
            LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
            LatLng(product.latitude!, product.longitude!),
          ]);
          _mapController.fitCamera(CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(80)));
        } else {
          throw Exception('No route found.');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Routing error: $e');
      setState(() => _isRouting = false);
      _showError('Unable to calculate a route.');
    }
  }

  void _stopNavigation() {
    setState(() {
      _navigationActive = false;
      _routePoints = [];
      _distanceToSelected = null;
      _timeToSelected = null;
      _selectedProduct = null;
    });
    _moveToCurrentLocation();
  }

  Future<void> _selectProduct(Product product) async {
    if (product.latitude == null || product.longitude == null) {
      _showError('This shop has no location registered.');
      return;
    }

    setState(() {
      _selectedProduct = product;
      _distanceToSelected = null;
      _timeToSelected = null;
      if (!_navigationActive) _routePoints = [];
      _refreshMarkers();
    });
    _mapController.move(LatLng(product.latitude!, product.longitude!), 16.0);
    _showProductDetails(product);

    if (_currentPosition != null) {
      try {
        final url = GeoapifyConfig.getRoutingUrl(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          product.latitude!,
          product.longitude!,
        );
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['features'] != null && data['features'].isNotEmpty) {
            final props = data['features'][0]['properties'];
            if (mounted) {
              setState(() {
                _distanceToSelected = (props['distance'] / 1000).toStringAsFixed(1) + ' km';
                int mins = (props['time'] / 60).round();
                _timeToSelected = mins < 60 ? '$mins min' : '${mins ~/ 60}h ${mins % 60}m';
              });
            }
          }
        }
      } catch (_) {}
    }
  }

  void _showProductDetails(Product product) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return _BusinessMapCard(
            product: product,
            distance: _distanceToSelected ?? _getDistanceString(product),
            time: _timeToSelected,
            onViewShop: () async {
              Navigator.pop(context);
              // Fetch business model to navigate
              final bizRes = await _supabase.from('businesses').select().eq('id', product.businessId).single();
              if (mounted) {
                Navigator.push(context, MaterialPageRoute(builder: (context) => BusinessProfileScreen(business: Business.fromMap(bizRes))));
              }
            },
            onViewProduct: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (context) => ProductDetailScreen(product: product)));
            },
            onGetDirections: () {
              Navigator.pop(context);
              _startNavigation(product);
            },
          );
        }
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppTheme.primary, behavior: SnackBarBehavior.floating),
    );
  }

  void _moveToLatLng(double lat, double lng, {double zoom = 15.0}) {
    _mapController.move(LatLng(lat, lng), zoom);
  }

  // --- UI BUILDERS ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(-6.7924, 39.2026), 
              initialZoom: 12.0,
              onTap: (tapPosition, latLng) {
                if (_externalSearchResults.isNotEmpty) {
                  setState(() => _externalSearchResults = []);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: GeoapifyConfig.getTileUrl(_currentStyle),
                userAgentPackageName: 'com.example.victory',
              ),
              if (_routePoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePoints,
                      color: AppTheme.primary,
                      strokeWidth: 6.0,
                      borderColor: Colors.white,
                      borderStrokeWidth: 2.0,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_currentPosition != null)
                    Marker(
                      point: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                      width: 60,
                      height: 60,
                      child: _UserLocationMarker(isLocating: _isLocating),
                    ),
                  
                  ..._groupedMarkers,
                ],
              ),
            ],
          ),

          if (!_navigationActive) ...[
            _buildSearchOverlay(),
            _buildCategoryChips(),
          ],

          if (_navigationActive) _buildNavigationPanel(),

          _buildMapControls(),

          if (!_navigationActive) _buildExplorePanel(),
          
          if (_isRouting)
            Positioned.fill(
              child: Container(
                color: Colors.black12,
                child: const Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(strokeWidth: 3),
                          SizedBox(width: 16),
                          Text('Finding best route...', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          
          if (_isLoading)
            Container(
              color: Colors.white,
              child: const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
            ),
        ],
      ),
    );
  }


  Widget _buildCategoryChips() {
    final categories = ['All', 'Food', 'Fashion', 'Electronics', 'Beauty', 'Services'];
    return Positioned(
      top: 130,
      left: 0,
      right: 0,
      child: SizedBox(
        height: 50,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final cat = categories[index];
            final isSelected = _selectedCategory == cat;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                selected: isSelected,
                label: Text(cat),
                labelStyle: TextStyle(
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? Colors.white : Colors.black87,
                  fontSize: 12,
                ),
                onSelected: (val) {
                  setState(() {
                    _selectedCategory = cat;
                    _applyFilters();
                  });
                },
                backgroundColor: Colors.white,
                selectedColor: AppTheme.primary,
                checkmarkColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                elevation: 2,
                shadowColor: Colors.black26,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSearchOverlay() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08), 
                    blurRadius: 15, 
                    offset: const Offset(0, 5)
                  )
                ],
                border: Border.all(color: Colors.grey.shade100),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _search,
                style: const TextStyle(fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'Search area, business or product...',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14, fontWeight: FontWeight.w500),
                  prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primary, size: 22),
                  suffixIcon: _searchController.text.isNotEmpty 
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20), 
                        onPressed: () {
                          _searchController.clear();
                          _search('');
                        }
                      )
                    : (_isSearching ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))) : null),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                ),
              ),
            ),
            
            if (_externalSearchResults.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                constraints: const BoxConstraints(maxHeight: 250),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)],
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _externalSearchResults.length,
                  itemBuilder: (context, index) {
                    final feature = _externalSearchResults[index];
                    return ListTile(
                      leading: const Icon(Icons.place_outlined, color: Colors.grey),
                      title: Text(feature['properties']['name'] ?? feature['properties']['formatted'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(feature['properties']['formatted'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => _onExternalResultTapped(feature),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationPanel() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 16, bottom: 20, left: 24, right: 24),
        decoration: const BoxDecoration(
          color: AppTheme.primary,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
          boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 15)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.navigation_rounded, color: Colors.white, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Navigate to', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                      Text(_selectedProduct?.businessName ?? 'Shop', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _stopNavigation,
                  icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _navInfoItem(Icons.straighten_rounded, _distanceToSelected ?? '--'),
                const SizedBox(width: 32),
                _navInfoItem(Icons.access_time_rounded, _timeToSelected ?? '--'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _navInfoItem(IconData icon, String value) {
    return Row(
      children: [
        Icon(icon, color: Colors.white70, size: 18),
        const SizedBox(width: 8),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
      ],
    );
  }

  Widget _buildMapControls() {
    return Positioned(
      right: 16,
      bottom: _navigationActive ? 40 : 150, 
      child: Column(
        children: [
          if (!_navigationActive) ...[
            _mapControlBtn(
              icon: _currentStyle == 'osm-carto' ? Icons.layers_rounded : Icons.map_rounded,
              onTap: () => setState(() => _currentStyle = _currentStyle == 'osm-carto' ? 'dark-matter' : 'osm-carto'),
            ),
            const SizedBox(height: 12),
          ],
          _mapControlBtn(icon: Icons.add_rounded, onTap: () => _mapController.move(_mapController.camera.center, _mapController.camera.zoom + 1)),
          const SizedBox(height: 12),
          _mapControlBtn(icon: Icons.remove_rounded, onTap: () => _mapController.move(_mapController.camera.center, _mapController.camera.zoom - 1)),
          const SizedBox(height: 12),
          _mapControlBtn(
            icon: Icons.my_location_rounded, 
            color: AppTheme.primary, 
            iconColor: Colors.white,
            onTap: _moveToCurrentLocation,
          ),
        ],
      ),
    );
  }

  Widget _mapControlBtn({required IconData icon, required VoidCallback onTap, Color? color, Color? iconColor}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Icon(icon, color: iconColor ?? AppTheme.textPrimary, size: 24),
      ),
    );
  }

  Widget _buildExplorePanel() {
    return DraggableScrollableSheet(
      key: _sheetKey,
      controller: _sheetController,
      initialChildSize: 0.15,
      minChildSize: 0.15,
      maxChildSize: 0.85,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 20, offset: const Offset(0, -5))],
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    const Text('Nearby Businesses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const Spacer(),
                    Text('${_filteredProducts.length} found', style: const TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _allProducts.isEmpty
                  ? _buildNoShopsInDatabaseState(scrollController)
                  : (_filteredProducts.isEmpty 
                      ? _buildEmptyState(scrollController)
                      : ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: _filteredProducts.length,
                          itemBuilder: (context, index) {
                            final product = _filteredProducts[index];
                            return _ExploreShopCard(
                              product: product,
                              distance: _getDistanceString(product),
                              onTap: () => _selectProduct(product),
                            );
                          },
                        )),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNoShopsInDatabaseState(ScrollController scrollController) {
    return SingleChildScrollView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 40),
        alignment: Alignment.center,
        child: Column(
          children: [
            const Icon(Icons.location_off_rounded, size: 64, color: AppTheme.primary),
            const SizedBox(height: 24),
            const Text(
              'No Businesses Registered',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            const Text(
              'We couldn\'t find any registered businesses with location data. Be the first to add your shop on City Mall!',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, height: 1.5),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterBusinessScreen()));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text('Register Your Shop', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _fetchMapData,
              child: const Text('Refresh Map'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ScrollController scrollController) {
    return SingleChildScrollView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 40),
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.storefront_rounded, size: 64, color: Colors.grey.shade200),
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                'No shops found matching your search',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () {
                _searchController.clear();
                _search('');
              },
              child: const Text('Reset search'),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserLocationMarker extends StatefulWidget {
  final bool isLocating;
  const _UserLocationMarker({required this.isLocating});

  @override
  State<_UserLocationMarker> createState() => _UserLocationMarkerState();
}

class _UserLocationMarkerState extends State<_UserLocationMarker> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 60 * _controller.value,
              height: 60 * _controller.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.primary.withValues(alpha: 1.0 - _controller.value),
              ),
            ),
            if (widget.isLocating)
              const SizedBox(width: 40, height: 40, child: CircularProgressIndicator(strokeWidth: 2)),
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BusinessMarker extends StatelessWidget {
  final String imageUrl;
  final bool isSelected;
  const _BusinessMarker({required this.imageUrl, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 200),
      scale: isSelected ? 1.3 : 1.0,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Icon(Icons.location_on_rounded, size: 60, color: isSelected ? AppTheme.accent : AppTheme.primary),
          Positioned(
            top: 6,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: CircleAvatar(
                radius: 16,
                backgroundColor: Colors.grey.shade100,
                backgroundImage: NetworkImage(imageUrl),
                onBackgroundImageError: (_, __) => const Icon(Icons.storefront, size: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreShopCard extends StatelessWidget {
  final Product product;
  final String distance;
  final VoidCallback onTap;

  const _ExploreShopCard({required this.product, required this.distance, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: onTap,
          contentPadding: const EdgeInsets.all(12),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              product.imageUrl, 
              width: 56, 
              height: 56, 
              fit: BoxFit.cover, 
              errorBuilder: (_, __, ___) => Container(
                color: Colors.grey.shade100, 
                width: 56, 
                height: 56, 
                child: const Icon(Icons.storefront),
              ),
            ),
          ),
          title: Text(product.businessName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(product.name, style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.location_on_rounded, size: 12, color: AppTheme.primary),
                  const SizedBox(width: 4),
                  Text(distance, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                ],
              ),
            ],
          ),
          trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
        ),
      ),
    );
  }
}

class _BusinessMapCard extends StatelessWidget {
  final Product product;
  final String distance;
  final String? time;
  final VoidCallback onViewShop;
  final VoidCallback onViewProduct;
  final VoidCallback onGetDirections;

  const _BusinessMapCard({
    required this.product,
    required this.distance,
    this.time,
    required this.onViewShop,
    required this.onViewProduct,
    required this.onGetDirections,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20)],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 24),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.network(
                    product.imageUrl, 
                    width: 80, 
                    height: 80, 
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 80, 
                      height: 80, 
                      color: Colors.grey.shade100, 
                      child: const Icon(Icons.storefront),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(product.businessName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                      Text(product.name, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          _infoTag(Icons.location_on, distance, AppTheme.primary),
                          if (time != null) _infoTag(Icons.access_time_rounded, time!, Colors.orange),
                          _infoTag(Icons.local_offer_rounded, AppTheme.formatCurrency(product.price), AppTheme.teal),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              product.description, 
              style: const TextStyle(color: Colors.grey, fontSize: 14, height: 1.5), 
              maxLines: 3, 
              overflow: TextOverflow.ellipsis
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onViewShop,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primary,
                      side: const BorderSide(color: AppTheme.primary, width: 2),
                      minimumSize: const Size(0, 56),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('View Shop', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: onViewProduct,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.teal,
                      side: const BorderSide(color: AppTheme.teal, width: 2),
                      minimumSize: const Size(0, 56),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('View Item', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onGetDirections,
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Get Directions', style: TextStyle(fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoTag(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
