import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../core/geoapify_config.dart';
import '../../core/app_theme.dart';
import '../../models/product.dart';
import '../../models/business.dart';
import '../../models/business_location.dart';
import '../../services/business_location_service.dart';
import '../../services/location_service.dart';
import '../main_navigation.dart';

class CreateScreen extends StatefulWidget {
  final Product? editProduct;
  const CreateScreen({super.key, this.editProduct});

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  final _supabase = Supabase.instance.client;
  final _locationService = BusinessLocationService();
  final _picker = ImagePicker();
  final PageController _pageController = PageController();

  int _currentStep = 0;
  bool _isPublishing = false;
  bool _isLoadingInitial = true;

  // Data
  List<XFile> _selectedMedia = [];
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  String _category = 'Fashion';
  
  Business? _selectedBusiness;
  List<Business> _userBusinesses = [];
  
  BusinessLocation? _selectedLocation;
  List<BusinessLocation> _savedLocations = [];

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    await _loadUserBusinesses();
    if (widget.editProduct != null) {
      _nameController.text = widget.editProduct!.name;
      _priceController.text = widget.editProduct!.price.toInt().toString();
      _descriptionController.text = widget.editProduct!.description;
      _category = widget.editProduct!.category;
      // In a real app, load existing images
    }
    setState(() => _isLoadingInitial = false);
  }

  Future<void> _loadUserBusinesses() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final response = await _supabase.from('businesses').select('*').eq('user_id', user.id);
      _userBusinesses = (response as List).map((b) => Business.fromMap(b)).toList();
      
      if (_userBusinesses.isNotEmpty) {
        _selectedBusiness = _userBusinesses.first;
        await _loadBusinessLocations(_selectedBusiness!.id);
      }
    } catch (e) {
      debugPrint('Error loading businesses: $e');
    }
  }

  Future<void> _loadBusinessLocations(String businessId) async {
    _savedLocations = await _locationService.getBusinessLocations(businessId);
    if (_savedLocations.isNotEmpty) {
      _selectedLocation = _savedLocations.firstWhere(
        (l) => l.isDefault, 
        orElse: () => _savedLocations.first
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // --- ACTIONS ---

  Future<void> _pickMedia() async {
    final List<XFile> images = await _picker.pickMultiImage();
    if (images.isNotEmpty) {
      setState(() => _selectedMedia.addAll(images));
    }
  }

  Future<void> _publish() async {
    if (_selectedMedia.isEmpty && widget.editProduct == null) {
      _showError('Please add at least one photo or video.');
      return;
    }
    if (_nameController.text.isEmpty || _priceController.text.isEmpty) {
      _showError('Name and price are required.');
      return;
    }
    if (_selectedBusiness == null) {
      _showError('A business profile is required to post.');
      return;
    }
    if (_selectedLocation == null) {
      _showError('Please select or add a location for this post.');
      return;
    }

    setState(() => _isPublishing = true);

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw 'Authentication required';

      String imageUrl = widget.editProduct?.imageUrl ?? '';
      
      // 1. Upload Media
      if (_selectedMedia.isNotEmpty) {
        final file = File(_selectedMedia.first.path);
        final fileName = '${DateTime.now().millisecondsSinceEpoch}_${_selectedMedia.first.name}';
        final path = 'products/$fileName';
        
        await _supabase.storage.from('media').upload(path, file);
        imageUrl = _supabase.storage.from('media').getPublicUrl(path);
      }

      // 2. Prepare Product Data
      final productData = {
        'title': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'price': double.tryParse(_priceController.text) ?? 0.0,
        'category': _category,
        'image_url': imageUrl,
        'business_id': _selectedBusiness!.id,
        'business_name': _selectedBusiness!.name,
        'location': _selectedLocation!.name,
        'latitude': _selectedLocation!.latitude,
        'longitude': _selectedLocation!.longitude,
        'location_id': _selectedLocation!.id,
        'user_id': user.id,
        'visibility': 'home_discover',
      };

      // 3. Save to DB
      if (widget.editProduct != null) {
        await _supabase.from('products').update(productData).eq('id', widget.editProduct!.id);
      } else {
        await _supabase.from('products').insert(productData);
      }

      if (mounted) {
        _showSuccess();
      }
    } catch (e) {
      _showError('Publish failed: $e');
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  void _showSuccess() {
    setState(() => _currentStep = 3);
  }

  // --- UI BUILDERS ---

  @override
  Widget build(BuildContext context) {
    if (_isLoadingInitial) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _currentStep == 3 ? null : AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(_currentStep == 0 ? Icons.close : Icons.arrow_back, color: Colors.black),
          onPressed: () {
            if (_currentStep == 0) Navigator.pop(context);
            else setState(() => _currentStep--);
          },
        ),
        title: const Text('Create Post', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
        centerTitle: true,
      ),
      body: _buildCurrentStep(),
      bottomNavigationBar: _currentStep == 3 ? null : _buildBottomBar(),
    );
  }

  Widget _buildCurrentStep() {
    if (_currentStep == 3) return _buildSuccessScreen();
    if (_currentStep == 2) return _buildPublishingOverlay();

    // Quick Mode Check: If business and location are already set
    if (_selectedBusiness != null && _selectedLocation != null && _currentStep == 0) {
      return _buildQuickModeStep();
    }

    switch (_currentStep) {
      case 0: return _buildMediaAndDetailsStep();
      case 1: return _buildBusinessAndLocationStep();
      default: return _buildSuccessScreen();
    }
  }

  Widget _buildQuickModeStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header showing quick mode status
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.bolt, color: Colors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your business is already set up!', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green)),
                      Text('Using saved business and location for faster posting.', style: TextStyle(color: Colors.green.shade700, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          // Business & Location Preview with Change option
          Row(
            children: [
              CircleAvatar(radius: 20, backgroundImage: NetworkImage(_selectedBusiness!.logoUrl)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_selectedBusiness!.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(_selectedLocation!.name, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: () => setState(() => _currentStep = 1), child: const Text('Change')),
            ],
          ),
          const Divider(height: 40),

          _buildMediaSelector(),
          const SizedBox(height: 32),
          
          const Text('Product Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _buildTextField('Product name *', _nameController, 'Nike Air Force 1'),
          _buildPriceField(),
          _buildCategoryDropdown(),
          
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildMediaAndDetailsStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Media Section
          _buildMediaSelector(),
          const SizedBox(height: 32),
          
          const Text('Product Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _buildTextField('Product name *', _nameController, 'e.g. Nike Air Force 1'),
          _buildPriceField(),
          _buildCategoryDropdown(),
          _buildTextField('Description', _descriptionController, 'Tell buyers more about it...', maxLines: 4),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildMediaSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _pickMedia,
          child: Container(
            width: double.infinity,
            height: 200,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.primary.withOpacity(0.1), width: 2),
            ),
            child: _selectedMedia.isEmpty
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.add_a_photo_rounded, color: AppTheme.primary, size: 32),
                    ),
                    const SizedBox(height: 16),
                    const Text('Add Photo or Video', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary)),
                    const Text('Tap to upload from gallery', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.file(File(_selectedMedia.first.path), fit: BoxFit.cover),
                ),
          ),
        ),
        if (_selectedMedia.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 80,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _selectedMedia.length + 1,
              itemBuilder: (context, index) {
                if (index == _selectedMedia.length) {
                  return GestureDetector(
                    onTap: _pickMedia,
                    child: Container(
                      width: 80,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F3F5),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.add, color: Colors.grey),
                    ),
                  );
                }
                return Stack(
                  children: [
                    Container(
                      width: 80,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        image: DecorationImage(image: FileImage(File(_selectedMedia[index].path)), fit: BoxFit.cover),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 16,
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedMedia.removeAt(index)),
                        child: const CircleAvatar(radius: 10, backgroundColor: Colors.black54, child: Icon(Icons.close, color: Colors.white, size: 12)),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, String hint, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(text: TextSpan(style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold), children: [
            TextSpan(text: label.replaceAll(' *', '')),
            if (label.contains('*')) const TextSpan(text: ' *', style: TextStyle(color: Colors.red)),
          ])),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            maxLines: maxLines,
            decoration: InputDecoration(
              hintText: hint,
              fillColor: const Color(0xFFF8F9FA),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Price *', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _priceController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: '0.00',
              suffixText: 'TSh',
              fillColor: const Color(0xFFF8F9FA),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryDropdown() {
    final categories = ['Fashion', 'Electronics', 'Food', 'Beauty', 'Home', 'Services'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Category *', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(16)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _category,
                isExpanded: true,
                items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setState(() => _category = v!),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessAndLocationStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Business', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _buildBusinessPicker(),
          
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              if (_savedLocations.isNotEmpty)
                TextButton(onPressed: _showAddLocationSheet, child: const Text('+ Add new')),
            ],
          ),
          const SizedBox(height: 16),
          if (_savedLocations.isEmpty)
            _buildEmptyLocationState()
          else
            _buildSavedLocationsList(),
          
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildBusinessPicker() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundImage: _selectedBusiness != null ? NetworkImage(_selectedBusiness!.logoUrl) : null,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_selectedBusiness?.name ?? 'No business profile', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(_selectedBusiness?.category ?? 'Establish your brand', style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
          TextButton(onPressed: () {}, child: const Text('Change')),
        ],
      ),
    );
  }

  Widget _buildEmptyLocationState() {
    return GestureDetector(
      onTap: _showAddLocationSheet,
      child: Container(
        padding: const EdgeInsets.all(32),
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTheme.primary.withOpacity(0.1), style: BorderStyle.none),
        ),
        child: const Column(
          children: [
            Icon(Icons.add_location_alt_rounded, color: AppTheme.primary, size: 40),
            SizedBox(height: 16),
            Text('Set up your business location', style: TextStyle(fontWeight: FontWeight.w800)),
            Text('Required for customers to find you on the map.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedLocationsList() {
    return Column(
      children: _savedLocations.map((loc) {
        final isSelected = _selectedLocation?.id == loc.id;
        return GestureDetector(
          onTap: () => setState(() => _selectedLocation = loc),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected ? Colors.red.shade50 : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isSelected ? AppTheme.primary : Colors.grey.shade100, width: 2),
            ),
            child: Row(
              children: [
                Icon(Icons.location_on_rounded, color: isSelected ? AppTheme.primary : Colors.grey),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(loc.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(loc.address, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                if (loc.isDefault)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                    child: const Text('Default', style: TextStyle(color: Colors.blue, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showAddLocationSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AddLocationSheet(
        businessId: _selectedBusiness?.id ?? '',
        onLocationAdded: (loc) {
          setState(() {
            _savedLocations.add(loc);
            _selectedLocation = loc;
          });
        },
      ),
    );
  }

  Widget _buildPublishingOverlay() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: AppTheme.primary),
          const SizedBox(height: 24),
          const Text('Publishing...', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          Text('Your product will be live in a few seconds.', style: TextStyle(color: Colors.grey.shade600)),
        ],
      ),
    );
  }

  Widget _buildSuccessScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
              child: const Icon(Icons.check, color: Colors.white, size: 64),
            ),
            const SizedBox(height: 32),
            const Text('Product Posted!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Text('Your product has been published successfully and is now visible on City Mall.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
            const SizedBox(height: 48),
            ElevatedButton(
              onPressed: () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (c) => const MainNavigation()), (r) => false),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, minimumSize: const Size(double.infinity, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              child: const Text('Go to Home', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => setState(() {
                _currentStep = 0;
                _selectedMedia = [];
                _nameController.clear();
                _priceController.clear();
                _descriptionController.clear();
              }),
              child: const Text('Create Another Post', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    bool isQuickMode = _selectedBusiness != null && _selectedLocation != null && _currentStep == 0;
    bool isNext = _currentStep == 0 && !isQuickMode;
    bool isFinish = _currentStep == 1 || isQuickMode;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
      ),
      child: ElevatedButton(
        onPressed: _isPublishing ? null : (isFinish ? _publish : () => setState(() => _currentStep++)),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          minimumSize: const Size(double.infinity, 56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: _isPublishing
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
          : Text(isFinish ? 'Post' : 'Next', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      ),
    );
  }
}

class _AddLocationSheet extends StatefulWidget {
  final String businessId;
  final Function(BusinessLocation) onLocationAdded;

  const _AddLocationSheet({required this.businessId, required this.onLocationAdded});

  @override
  State<_AddLocationSheet> createState() => _AddLocationSheetState();
}

class _AddLocationSheetState extends State<_AddLocationSheet> {
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final MapController _mapController = MapController();
  LatLng _selectedLatLng = const LatLng(-6.7460, 39.2120);
  LatLng? _userLatLng;
  bool _isSaving = false;
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final position = await Geolocator.getCurrentPosition();
        final latLng = LatLng(position.latitude, position.longitude);
        setState(() {
          _selectedLatLng = latLng;
          _userLatLng = latLng;
          _isLocating = false;
        });
        _mapController.move(latLng, 15.0);
        _reverseGeocode(position.latitude, position.longitude);
      } else {
        setState(() => _isLocating = false);
      }
    } catch (e) {
      debugPrint('Error getting current location: $e');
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
          if (mounted) {
            setState(() {
              _addressController.text = address;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Reverse geocode error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white, 
        borderRadius: BorderRadius.vertical(top: Radius.circular(32))
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 24),
          const Text('Select Location', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 24),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('Location Name'),
                  TextField(
                    controller: _nameController, 
                    decoration: InputDecoration(
                      hintText: 'e.g. Makongo Branch',
                      fillColor: const Color(0xFFF8F9FA),
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    )
                  ),
                  const SizedBox(height: 16),
                  _buildLabel('Address'),
                  TextField(
                    controller: _addressController, 
                    decoration: InputDecoration(
                      hintText: 'Kariakoo, Dar es Salaam',
                      fillColor: const Color(0xFFF8F9FA),
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    )
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Pin on Map', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      TextButton.icon(
                        onPressed: _isLocating ? null : _getCurrentLocation,
                        icon: _isLocating 
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.my_location, size: 16),
                        label: const Text('Use current location', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 350,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24), 
                      border: Border.all(color: Colors.grey.shade100, width: 2)
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: _mapController,
                            options: MapOptions(
                              initialCenter: _selectedLatLng,
                              initialZoom: 14.0,
                              onTap: (p, ll) {
                                setState(() => _selectedLatLng = ll);
                                _reverseGeocode(ll.latitude, ll.longitude);
                              },
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: GeoapifyConfig.getTileUrl('osm-carto'),
                                userAgentPackageName: 'com.example.victory',
                              ),
                              MarkerLayer(markers: [
                                if (_userLatLng != null)
                                  Marker(
                                    point: _userLatLng!,
                                    width: 20,
                                    height: 20,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.blue.withOpacity(0.3),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      child: Center(
                                        child: Container(
                                          width: 10,
                                          height: 10,
                                          decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                                        ),
                                      ),
                                    ),
                                  ),
                                Marker(
                                  point: _selectedLatLng, 
                                  width: 40,
                                  height: 40,
                                  child: const Icon(Icons.location_on, color: AppTheme.primary, size: 40)
                                ),
                              ]),
                            ],
                          ),
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4)],
                              ),
                              child: const Text('Tap map to move pin', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveLocation,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary, 
                minimumSize: const Size(double.infinity, 56), 
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
              ),
              child: _isSaving 
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Save Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
    );
  }

  Future<void> _saveLocation() async {
    if (_nameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a location name')));
      return;
    }
    setState(() => _isSaving = true);
    
    final loc = BusinessLocation(
      id: '', // Will be generated by DB if we were doing a real insert, but here we just pass it to the service
      businessId: widget.businessId,
      name: _nameController.text,
      address: _addressController.text,
      latitude: _selectedLatLng.latitude,
      longitude: _selectedLatLng.longitude,
      isDefault: true,
      createdAt: DateTime.now(),
    );

    try {
      final service = BusinessLocationService();
      final saved = await service.addLocation(loc);
      widget.onLocationAdded(saved);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Save location error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
