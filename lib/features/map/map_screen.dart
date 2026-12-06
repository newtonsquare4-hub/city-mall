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
import '../../core/responsive.dart';
import '../../models/business.dart';
import '../../models/product.dart';
import '../../widgets/user_avatar.dart';
import '../../widgets/product_media_preview.dart';
import '../../services/post_sync_service.dart';
import '../discover/product_detail_screen.dart';
import '../profile/business_profile_screen.dart';
import '../profile/register_business_screen.dart';
import '../messages/chat_screen.dart';

class MapScreen extends StatefulWidget {
  final Business? targetBusiness;
  final Product? targetProduct;

  const MapScreen({
    super.key,
    this.targetBusiness,
    this.targetProduct,
  });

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

  // Businesses & Products Grouped Data
  List<Business> _allBusinesses = [];
  List<Business> _filteredBusinesses = [];
  List<Product> _allProducts = [];
  List<Product> _filteredProducts = [];
  final Map<String, List<Product>> _businessProductsMap = {};
  List<Marker> _groupedMarkers = [];

  String _selectedCategory = 'All';
  bool _isLoading = true;

  // Routing & Selection Data
  List<LatLng> _routePoints = [];
  bool _isLocating = false;
  bool _isRouting = false;
  String? _distanceToSelected;
  String? _timeToSelected;
  Business? _selectedBusiness;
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
    PostSyncService.deletedPostIdNotifier.addListener(_onGlobalPostDeleted);
    _initMap();
    _setupRealtime();
  }

  void _onGlobalPostDeleted() {
    final deletedId = PostSyncService.deletedPostIdNotifier.value;
    if (deletedId == null) return;
    if (mounted) {
      setState(() {
        _allProducts.removeWhere((p) => p.id == deletedId);
        _filteredProducts.removeWhere((p) => p.id == deletedId);
        for (final list in _businessProductsMap.values) {
          list.removeWhere((p) => p.id == deletedId);
        }
      });
    }
  }

  void _setupRealtime() {
    _productsChannel = _supabase.channel('public:products:map').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'products',
      callback: (payload) {
        if (mounted) {
          if (payload.eventType == PostgresChangeEvent.delete) {
            final deletedId = payload.oldRecord['id']?.toString();
            if (deletedId != null) {
              setState(() {
                _allProducts.removeWhere((p) => p.id == deletedId);
                _filteredProducts.removeWhere((p) => p.id == deletedId);
                for (final list in _businessProductsMap.values) {
                  list.removeWhere((p) => p.id == deletedId);
                }
              });
            }
          } else {
            _fetchMapData();
          }
        }
      },
    )..subscribe();
  }

  @override
  void dispose() {
    PostSyncService.deletedPostIdNotifier.removeListener(_onGlobalPostDeleted);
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

    // Priority 1: Target Product Location
    if (widget.targetProduct != null) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          final targetBiz = _allBusinesses.firstWhere(
            (b) => b.id == widget.targetProduct!.businessId,
            orElse: () => Business(
              id: widget.targetProduct!.businessId,
              name: widget.targetProduct!.businessName,
              logoUrl: '',
              category: widget.targetProduct!.category,
              location: widget.targetProduct!.location,
              description: widget.targetProduct!.description,
              latitude: widget.targetProduct!.latitude,
              longitude: widget.targetProduct!.longitude,
              userId: widget.targetProduct!.businessId,
            ),
          );
          if (targetBiz.latitude != null && targetBiz.longitude != null) {
            _selectBusiness(targetBiz);
          }
        }
      });
    } else if (widget.targetBusiness != null && widget.targetBusiness!.latitude != null) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          _selectBusiness(widget.targetBusiness!);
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
          _sortBusinessesByDistance();
        });
        if (widget.targetBusiness == null && widget.targetProduct == null) {
          _moveToCurrentLocation();
        }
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
          if (!_navigationActive) _sortBusinessesByDistance();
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

  // --- DATA LOGIC: Group Products by Business ID ---

  Future<void> _fetchMapData() async {
    setState(() => _isLoading = true);
    try {
      // 1. Query businesses with registered GPS coordinates
      final bizResponse = await _supabase
          .from('businesses')
          .select()
          .not('latitude', 'is', null)
          .not('longitude', 'is', null);

      // 2. Query products with map-relevant fields & limit
      final prodResponse = await _supabase
          .from('products')
          .select('id, name, title, price, primary_image_url, image_url, latitude, longitude, business_id, location, category')
          .order('created_at', ascending: false)
          .limit(300);

      final List rawBiz = bizResponse as List;
      final List rawProd = prodResponse as List;

      final List<Business> businesses = [];
      final Map<String, List<Product>> bizProducts = {};

      for (final item in rawBiz) {
        final b = Business.fromMap(Map<String, dynamic>.from(item));
        if (b.latitude != null && b.longitude != null) {
          businesses.add(b);
          bizProducts[b.id] = [];
        }
      }

      final List<Product> allProds = [];
      for (final item in rawProd) {
        final p = Product.fromMap(Map<String, dynamic>.from(item));
        allProds.add(p);
        if (p.businessId.isNotEmpty && bizProducts.containsKey(p.businessId)) {
          bizProducts[p.businessId]!.add(p);
        }
      }

      if (mounted) {
        setState(() {
          _allBusinesses = businesses;
          _allProducts = allProds;
          _businessProductsMap.clear();
          _businessProductsMap.addAll(bizProducts);
          _applyFilters();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching map data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        _showError('Unable to load nearby business locations.');
      }
    }
  }

  void _applyFilters() {
    String query = _searchController.text.toLowerCase();

    _filteredBusinesses = _allBusinesses.where((b) {
      final prods = _businessProductsMap[b.id] ?? [];

      bool matchesCategory = _selectedCategory == 'All' ||
          b.category.toLowerCase() == _selectedCategory.toLowerCase() ||
          prods.any((p) => p.category.toLowerCase() == _selectedCategory.toLowerCase());

      bool matchesSearch = query.isEmpty ||
          b.name.toLowerCase().contains(query) ||
          b.category.toLowerCase().contains(query) ||
          b.location.toLowerCase().contains(query) ||
          prods.any((p) => p.name.toLowerCase().contains(query));

      return matchesCategory && matchesSearch;
    }).toList();

    _filteredProducts = _allProducts.where((p) {
      bool matchesCategory = _selectedCategory == 'All' || p.category.toLowerCase() == _selectedCategory.toLowerCase();
      bool matchesSearch = query.isEmpty ||
          p.name.toLowerCase().contains(query) ||
          p.businessName.toLowerCase().contains(query) ||
          p.location.toLowerCase().contains(query);
      return matchesCategory && matchesSearch;
    }).toList();

    _sortBusinessesByDistance();
    _refreshMarkers();
  }

  void _refreshMarkers() {
    _groupedMarkers = _filteredBusinesses.map((b) {
      return Marker(
        point: LatLng(b.latitude!, b.longitude!),
        width: 60,
        height: 60,
        child: GestureDetector(
          onTap: () => _selectBusiness(b),
          child: _BusinessMarker(
            logoUrl: b.logoUrl,
            name: b.name,
            isSelected: _selectedBusiness?.id == b.id,
          ),
        ),
      );
    }).toList();
  }

  void _sortBusinessesByDistance() {
    if (_currentPosition == null || _filteredBusinesses.isEmpty) return;
    _filteredBusinesses.sort((a, b) {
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

  String _getBusinessDistanceString(Business b) {
    if (_currentPosition == null || b.latitude == null) return '';
    double distance = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      b.latitude!,
      b.longitude!,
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

  Future<void> _startNavigationToBusiness(Business business) async {
    if (business.latitude == null || business.longitude == null) {
      _showError('Business location unavailable.');
      return;
    }

    if (_currentPosition == null) {
      await _checkLocationPermission();
      if (_currentPosition == null) return;
    }

    setState(() {
      _isRouting = true;
      _routePoints = [];
      _selectedBusiness = business;
    });

    try {
      final url = GeoapifyConfig.getRoutingUrl(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        business.latitude!,
        business.longitude!,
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
            _distanceToSelected = '${(properties['distance'] / 1000).toStringAsFixed(1)} km';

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
            LatLng(business.latitude!, business.longitude!),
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
      _selectedBusiness = null;
    });
    _moveToCurrentLocation();
  }

  Future<void> _selectBusiness(Business business) async {
    if (business.latitude == null || business.longitude == null) {
      _showError('This shop has no GPS location registered.');
      return;
    }

    setState(() {
      _selectedBusiness = business;
      _distanceToSelected = null;
      _timeToSelected = null;
      if (!_navigationActive) _routePoints = [];
      _refreshMarkers();
    });

    _mapController.move(LatLng(business.latitude!, business.longitude!), 16.0);
    _showBusinessDetails(business);

    if (_currentPosition != null) {
      try {
        final url = GeoapifyConfig.getRoutingUrl(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          business.latitude!,
          business.longitude!,
        );
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['features'] != null && data['features'].isNotEmpty) {
            final props = data['features'][0]['properties'];
            if (mounted) {
              setState(() {
                _distanceToSelected = '${(props['distance'] / 1000).toStringAsFixed(1)} km';
                int mins = (props['time'] / 60).round();
                _timeToSelected = mins < 60 ? '$mins min' : '${mins ~/ 60}h ${mins % 60}m';
              });
            }
          }
        }
      } catch (_) {}
    }
  }

  void _showBusinessDetails(Business business) {
    final products = _businessProductsMap[business.id] ?? [];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return _BusinessMapCard(
            business: business,
            products: products,
            distance: _distanceToSelected ?? _getBusinessDistanceString(business),
            time: _timeToSelected,
            onViewShop: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessProfileScreen(business: business)));
            },
            onMessageSeller: () {
              Navigator.pop(context);
              final me = _supabase.auth.currentUser?.id;
              if (me == null) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in to message')));
                return;
              }
              if (business.userId.isNotEmpty) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(otherParticipantName: business.name, otherParticipantId: business.userId)));
              }
            },
            onGetDirections: () {
              Navigator.pop(context);
              _startNavigationToBusiness(business);
            },
          );
        },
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

  Widget _buildDesktopMap(BuildContext context) {
    return Row(
      children: [
        // 1. Desktop Side Panel
        Container(
          width: 400,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(right: BorderSide(color: AppTheme.border, width: 1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Explore Nearby Shops', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: AppTheme.textPrimary)),
                    const SizedBox(height: 6),
                    const Text('Find verified shops and local businesses in your area', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 24),
                    _buildSearchOverlayDesktop(),
                    const SizedBox(height: 16),
                    _buildCategoryChipsDesktop(),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                child: Row(
                  children: [
                    const Text('SHOPS & STORES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: AppTheme.textMuted)),
                    const Spacer(),
                    Text('${_filteredBusinesses.length} found', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.textSecondary)),
                  ],
                ),
              ),
              Expanded(
                child: _allBusinesses.isEmpty
                    ? _buildNoShopsInDatabaseState(ScrollController())
                    : (_filteredBusinesses.isEmpty
                        ? _buildEmptyState(ScrollController())
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: _filteredBusinesses.length,
                            itemBuilder: (c, i) {
                              final biz = _filteredBusinesses[i];
                              final isSel = _selectedBusiness?.id == biz.id;
                              final prods = _businessProductsMap[biz.id] ?? [];
                              return _ExploreShopCard(
                                business: biz,
                                productCount: prods.length,
                                distance: _getBusinessDistanceString(biz),
                                selected: isSel,
                                onTap: () => _selectBusiness(biz),
                              );
                            },
                          )),
              ),
            ],
          ),
        ),
        // 2. Main Map Area
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: const LatLng(-6.7924, 39.2026),
                  initialZoom: 12.0,
                  onTap: (_, __) { if (_externalSearchResults.isNotEmpty) setState(() => _externalSearchResults = []); },
                ),
                children: [
                  TileLayer(urlTemplate: GeoapifyConfig.getTileUrl(_currentStyle), userAgentPackageName: 'com.example.victory'),
                  if (_routePoints.isNotEmpty) PolylineLayer(polylines: [Polyline(points: _routePoints, color: AppTheme.primary, strokeWidth: 5.0, borderColor: Colors.white, borderStrokeWidth: 2.0)]),
                  MarkerLayer(markers: [if (_currentPosition != null) Marker(point: LatLng(_currentPosition!.latitude, _currentPosition!.longitude), width: 60, height: 60, child: _UserLocationMarker(isLocating: _isLocating)), ..._groupedMarkers]),
                ],
              ),
              if (_navigationActive) _buildNavigationPanel(),

              // Map Style Toggle
              Positioned(
                top: 24, right: 24,
                child: _mapControlBtn(
                  icon: _currentStyle == 'osm-carto' ? Icons.layers_rounded : Icons.map_rounded,
                  onTap: () => setState(() => _currentStyle = _currentStyle == 'osm-carto' ? 'dark-matter' : 'osm-carto'),
                ),
              ),

              // Bottom Map Controls
              Positioned(
                right: 24, bottom: 32,
                child: Column(
                  children: [
                    _mapControlBtn(icon: Icons.add_rounded, onTap: () => _mapController.move(_mapController.camera.center, _mapController.camera.zoom + 1)),
                    const SizedBox(height: 12),
                    _mapControlBtn(icon: Icons.remove_rounded, onTap: () => _mapController.move(_mapController.camera.center, _mapController.camera.zoom - 1)),
                    const SizedBox(height: 12),
                    _mapControlBtn(icon: Icons.my_location_rounded, color: AppTheme.primary, iconColor: Colors.white, onTap: _moveToCurrentLocation),
                  ],
                ),
              ),

              // Floating Selected Business Map Card (Desktop)
              if (_selectedBusiness != null && !_navigationActive)
                Positioned(
                  bottom: 24,
                  left: 24,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _BusinessMapCard(
                      business: _selectedBusiness!,
                      products: _businessProductsMap[_selectedBusiness!.id] ?? [],
                      distance: _distanceToSelected ?? _getBusinessDistanceString(_selectedBusiness!),
                      time: _timeToSelected,
                      onViewShop: () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessProfileScreen(business: _selectedBusiness!)));
                      },
                      onMessageSeller: () {
                        final me = _supabase.auth.currentUser?.id;
                        if (me == null) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in to message')));
                          return;
                        }
                        if (_selectedBusiness!.userId.isNotEmpty) {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(otherParticipantName: _selectedBusiness!.name, otherParticipantId: _selectedBusiness!.userId)));
                        }
                      },
                      onGetDirections: () {
                        _startNavigationToBusiness(_selectedBusiness!);
                      },
                    ),
                  ),
                ),

              if (_isRouting) Positioned.fill(child: Container(color: Colors.black.withValues(alpha: 0.1), child: const Center(child: Card(elevation: 12, child: Padding(padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16), child: Row(mainAxisSize: MainAxisSize.min, children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.primary)), SizedBox(width: 16), Text('Optimizing route…', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14))])))))),
              if (_isLoading) Container(color: Colors.white.withValues(alpha: 0.8), child: const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.primary)))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchOverlayDesktop() {
    return Container(
      decoration: BoxDecoration(color: AppTheme.surfaceHover, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.border)),
      child: TextField(
        controller: _searchController, onChanged: _search,
        cursorColor: AppTheme.primary,
        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
        decoration: InputDecoration(hintText: 'Search area, shop, product…', hintStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 13), prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.textMuted, size: 18), border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), filled: false, suffixIcon: _isSearching ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary))) : (_searchController.text.isNotEmpty ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () { _searchController.clear(); _search(''); }) : null)),
      ),
    );
  }

  Widget _buildCategoryChipsDesktop() {
    final categories = ['All', 'Food', 'Fashion', 'Electronics', 'Beauty', 'Services'];
    return SizedBox(
      height: 32,
      child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: categories.length, separatorBuilder: (_, __) => const SizedBox(width: 7), itemBuilder: (c, i) {
        final cat = categories[i]; final sel = _selectedCategory == cat;
        return ChoiceChip(
          label: Text(cat, style: TextStyle(fontSize: 12.5, fontWeight: sel ? FontWeight.w700 : FontWeight.w600, color: sel ? Colors.white : AppTheme.textPrimary)),
          selected: sel,
          onSelected: (_) => setState(() { _selectedCategory = cat; _applyFilters(); }),
          selectedColor: AppTheme.textPrimary,
          backgroundColor: Colors.white,
          side: BorderSide(color: sel ? AppTheme.textPrimary : AppTheme.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
          showCheckmark: false,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (Responsive.isDesktop(context)) {
      return Scaffold(backgroundColor: Colors.white, body: _buildDesktopMap(context));
    }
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
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
                border: Border.all(color: Colors.grey.shade100),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _search,
                style: const TextStyle(fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'Search area, shop, or product...',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14, fontWeight: FontWeight.w500),
                  prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primary, size: 22),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () {
                            _searchController.clear();
                            _search('');
                          },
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
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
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
                      Text(_selectedBusiness?.name ?? 'Shop', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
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
      initialChildSize: 0.22,
      minChildSize: 0.15,
      maxChildSize: 0.85,
      snap: true,
      snapSizes: const [0.15, 0.5, 0.85],
      snapAnimationDuration: const Duration(milliseconds: 250),
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 20, offset: const Offset(0, -5))],
          ),
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final current = _sheetController.isAttached ? _sheetController.size : 0.15;
                  final target = current < 0.4 ? 0.85 : 0.15;
                  _sheetController.animateTo(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
                },
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 4),
                    child: Column(
                      children: [
                        Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
                        const SizedBox(height: 12),
                        AnimatedBuilder(
                          animation: _sheetController,
                          builder: (context, _) {
                            final count = _filteredBusinesses.length;
                            return Column(
                              children: [
                                Row(
                                  children: [
                                    const Text('Nearby Shops', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(100)),
                                      child: Text('$count found', style: TextStyle(color: Colors.grey.shade700, fontSize: 12, fontWeight: FontWeight.w700)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    count == 0
                                        ? 'No nearby business locations registered'
                                        : '$count nearby shop${count == 1 ? '' : 's'} registered',
                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFF1F3F5)),
              const SizedBox(height: 8),
              Expanded(
                child: _isLoading
                    ? ListView(
                        controller: scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 32),
                          const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                          const SizedBox(height: 16),
                          Center(child: Text('Finding nearby shops...', style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w600))),
                        ],
                      )
                    : _allBusinesses.isEmpty
                        ? _buildNoShopsInDatabaseState(scrollController)
                        : (_filteredBusinesses.isEmpty
                            ? _buildEmptyState(scrollController)
                            : ListView.builder(
                                controller: scrollController,
                                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                itemCount: _filteredBusinesses.length,
                                itemBuilder: (context, index) {
                                  final biz = _filteredBusinesses[index];
                                  final prods = _businessProductsMap[biz.id] ?? [];
                                  return _ExploreShopCard(
                                    business: biz,
                                    productCount: prods.length,
                                    distance: _getBusinessDistanceString(biz),
                                    selected: _selectedBusiness?.id == biz.id,
                                    onTap: () => _selectBusiness(biz),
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
              'No Shops Registered',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            const Text(
              'We couldn\'t find any registered shops with GPS location data. Be the first to add your shop location on Mova!',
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
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BusinessMarker extends StatelessWidget {
  final String logoUrl;
  final String name;
  final bool isSelected;

  const _BusinessMarker({
    required this.logoUrl,
    required this.name,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 200),
      scale: isSelected ? 1.25 : 1.0,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Icon(Icons.location_on_rounded, size: 58, color: isSelected ? AppTheme.accent : AppTheme.primary),
          Positioned(
            top: 5,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: UserAvatar(
                avatarUrl: logoUrl,
                name: name,
                radius: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreShopCard extends StatefulWidget {
  final Business business;
  final int productCount;
  final String distance;
  final VoidCallback onTap;
  final bool selected;

  const _ExploreShopCard({
    required this.business,
    required this.productCount,
    required this.distance,
    required this.onTap,
    this.selected = false,
  });

  @override
  State<_ExploreShopCard> createState() => _ExploreShopCardState();
}

class _ExploreShopCardState extends State<_ExploreShopCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFFEF2F2) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? const Color(0xFFFCA5A5) : (_hover ? AppTheme.borderStrong : AppTheme.border), width: sel ? 1.4 : 1),
            boxShadow: sel ? [BoxShadow(color: AppTheme.primary.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 4))] : (_hover ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))] : null),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.all(11),
                child: Row(
                  children: [
                    UserAvatar(
                      avatarUrl: widget.business.logoUrl,
                      name: widget.business.name,
                      radius: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.business.name,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppTheme.textPrimary, letterSpacing: -0.1),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (widget.business.isVerified) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified_rounded, color: Colors.blue, size: 13),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.business.category} • ${widget.productCount} ${widget.productCount == 1 ? 'item' : 'items'} available',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(color: sel ? AppTheme.primary.withValues(alpha: 0.12) : AppTheme.surfaceHover, borderRadius: BorderRadius.circular(100)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.location_on_rounded, size: 10, color: AppTheme.primary),
                                    const SizedBox(width: 3),
                                    Text(widget.distance, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.primary)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  widget.business.location,
                                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: sel ? AppTheme.primary : AppTheme.surfaceHover, shape: BoxShape.circle),
                      child: Icon(Icons.chevron_right_rounded, size: 14, color: sel ? Colors.white : AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BusinessMapCard extends StatelessWidget {
  final Business business;
  final List<Product> products;
  final String distance;
  final String? time;
  final VoidCallback onViewShop;
  final VoidCallback onMessageSeller;
  final VoidCallback onGetDirections;

  const _BusinessMapCard({
    required this.business,
    required this.products,
    required this.distance,
    this.time,
    required this.onViewShop,
    required this.onMessageSeller,
    required this.onGetDirections,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20)],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 38, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 20),

            // Shop Logo & Title Header
            Row(
              children: [
                UserAvatar(
                  avatarUrl: business.logoUrl,
                  name: business.name,
                  radius: 30,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              business.name,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (business.isVerified) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified_rounded, color: Colors.blue, size: 16),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(business.category, style: const TextStyle(color: AppTheme.goldDark, fontWeight: FontWeight.w700, fontSize: 13)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _infoTag(Icons.location_on, distance, AppTheme.primary),
                          if (time != null) _infoTag(Icons.access_time_rounded, time!, Colors.orange),
                          _infoTag(Icons.inventory_2_outlined, '${products.length} ${products.length == 1 ? 'item' : 'items'}', AppTheme.teal),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (business.description.isNotEmpty) ...[
              Text(
                business.description,
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.45),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
            ],

            // Products Catalog from this Shop
            if (products.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Available Products from this Shop', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: AppTheme.textPrimary)),
                  Text('${products.length} found', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 130,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: products.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final p = products[idx];
                    return GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p)));
                      },
                      child: Container(
                        width: 110,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FA),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: ProductMediaPreview(product: p, width: double.infinity, fit: BoxFit.cover),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: AppTheme.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(AppTheme.formatCurrency(p.price), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: AppTheme.goldDark)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Action Buttons (View Shop, Message Seller, Directions)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onViewShop,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primary,
                      side: const BorderSide(color: AppTheme.primary, width: 1.5),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('View Shop Profile', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onMessageSeller,
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                    label: const Text('Message', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.teal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            ElevatedButton.icon(
              onPressed: onGetDirections,
              icon: const Icon(Icons.navigation_rounded, size: 18),
              label: const Text('Get Directions', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoTag(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
